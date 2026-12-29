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
var hud: Label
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
		for an in ["parado", "correr", "andar"]:
			if ap.has_animation(an):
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
	Jogo.entidade_dano.connect(_levou_dano)
	Jogo.entidade_ataca.connect(_atacou)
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
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.76, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.62, 0.76, 0.9)
	env.environment.fog_density = 0.004
	add_child(env)

func _interface():
	var tela := CanvasLayer.new()
	add_child(tela)
	joy = preload("res://telas/joystick.gd").new()
	joy.set_anchors_preset(Control.PRESET_FULL_RECT)
	tela.add_child(joy)
	hud = Label.new()
	hud.position = Vector2(16, 10)
	_contorno(hud, 22)
	tela.add_child(hud)
	aviso = Label.new()
	aviso.position = Vector2(16, 44)
	_contorno(aviso, 24)
	aviso.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	aviso.text = "Entrando no mundo..."
	tela.add_child(aviso)
	var sair := Button.new()
	sair.text = "  Sair  "
	sair.add_theme_font_size_override("font_size", 24)
	sair.focus_mode = Control.FOCUS_NONE
	sair.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	sair.position = Vector2(-150, 12)
	sair.pressed.connect(_sair)
	tela.add_child(sair)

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
	if nm == "" or not terreno.carregar(nm):
		aviso.text = "O mapa %d ainda nao foi convertido para o celular.\nPor enquanto so Berneo." % m
	else:
		aviso.text = ""
	# espera a fisica registrar as colisoes dos objetos (piso do castelo, pontes) antes de por o boneco no chao
	await get_tree().physics_frame
	await get_tree().physics_frame
	if Jogo.no_mundo:
		_posicionar()
	# cena pronta: o servidor responde com a posicao salva e os monstros por perto (igual ao PC)
	await get_tree().process_frame
	Jogo.cena_pronta()

func _posicionar():
	if Jogo.equip != _eu_equip:              # o servidor mandou o que esta vestido de verdade
		_eu_equip = Jogo.equip.duplicate()
		_vestir(eu.get_node("modelo"), eu.get_meta("classe_modelo"), Jogo.equip)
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

func _atacou(id: int):
	var n: Node3D = marcas.get(id)
	var e = Jogo.entidades.get(id)
	if n and e and not n.has_meta("morto"):
		_tocar_uma_vez(n, e, "ataque")

## animacao que nao repete (dano, ataque): enquanto toca, o andar/parado nao troca
func _tocar_uma_vez(n: Node3D, e: Dictionary, quer: String):
	var a = n.get_node_or_null("modelo")
	var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false) if a else null
	if ap == null or not ap.has_animation(quer):
		return
	ap.play(quer, 0.1)
	e["trava_anim"] = Time.get_ticks_msec() + int(ap.get_animation(quer).length * 1000.0)

## morreu: animacao de morte (para no ultimo quadro), some a barra e o nome; o corpo fica ate o 04/03
func _morrer(id: int, ja_caido := false):
	var n: Node3D = marcas.get(id)
	if n == null or n.has_meta("morto"):
		return
	n.set_meta("morto", Time.get_ticks_msec())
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
	if n.has_meta("morto"):                    # deixa o corpo terminar de cair antes de sumir
		var falta := SOME_CORPO - (Time.get_ticks_msec() - int(n.get_meta("morto"))) / 1000.0
		if falta > 0.0:
			get_tree().create_timer(falta).timeout.connect(func(): if is_instance_valid(n): n.queue_free())
			return
	n.queue_free()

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
			_animar(n, ("andar" if e["modo"] == 0 else "correr") if anda else "parado")

# ---------- meu movimento ----------
func _process(d: float):
	_mover_outros(d)
	if not Jogo.no_mundo or terreno == null:
		_camera()
		return
	var v: Vector2 = joy.vetor
	var k := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if k.length() > 0.1:
		v = k.limit_length(1.0)
	var p := Jogo.pos
	if v.length() > 0.2:
		# direcao relativa a camera: frente da camera = para onde o boneco vai
		var f := Vector2(-sin(yaw), -cos(yaw))        # frente no Godot (x, z)
		var r := Vector2(cos(yaw), -sin(yaw))
		var g := (r * v.x - f * v.y).normalized()     # direcao no Godot (x, z)
		var dir := Vector2(g.x, -g.y)                 # no jogo: y = -z do Godot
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
		_animar(eu, "correr")
		_envio -= d
		if not _andando or _envio <= 0.0 or dir.angle_to(_dir_env) > 0.25 or dir.angle_to(_dir_env) < -0.25:
			_andando = true
			_envio = ENVIO
			_dir_env = dir
			Jogo.andar(p, Vector3(p.x + dir.x * FRENTE, p.y + dir.y * FRENTE, p.z), 1)
	elif _andando:
		_andando = false
		Jogo.andar(p, p, 2)
		_animar(eu, "parado")
	eu.position = terreno.para_godot(p.x, p.y, p.z)
	hud.text = "%s  Nv %d   |   Berneo  x %d  y %d   |   %d FPS" % [Jogo.nome, Jogo.nivel, int(p.x), int(p.y), Engine.get_frames_per_second()]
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
