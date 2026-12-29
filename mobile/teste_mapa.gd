extends Node3D
# Etapa 0: bloco de Berneo (berneo65, onde fica a cidade) + a Aranha Pequena em cima do chao.
var bloco
var aranha: Node3D
var ap: AnimationPlayer
var cam: Camera3D
var ang := 0.0
var fps: Label
var anims := ["004_IDL1", "007_FMV1", "022_PAT1", "023_PAT2", "050_DMG1", "065_FTLS1"]
var anim_i := 0
var b_res: Button
var b_chao: Button
var b_anim: Button
var b_fps: Button
var resolucoes := [1.0, 0.75, 0.5]
var res_i := 1  # padrao 75% (decidido no teste do Redmi Note 13)
var simples := false
var limites := [0, 30, 60]
var lim_i := 0
var tam_nativo := Vector2i.ZERO

func _botao(pai: Control, f: Callable) -> Button:
	var b := Button.new()
	b.add_theme_font_size_override("font_size", 20)
	b.custom_minimum_size = Vector2(260, 56)
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(f)
	pai.add_child(b)
	return b

func _trocar_res():
	res_i = (res_i + 1) % resolucoes.size()
	_aplicar()

func _trocar_chao():
	simples = not simples
	_aplicar()

func _trocar_anim():
	anim_i = (anim_i + 1) % anims.size()
	ap.play(anims[anim_i])
	_aplicar()

func _trocar_limite():
	lim_i = (lim_i + 1) % limites.size()
	_aplicar()

func _aplicar():
	var win := get_window()
	if tam_nativo == Vector2i.ZERO:
		tam_nativo = win.size
	var r: float = resolucoes[res_i]
	# o jogo desenha numa tela menor e o celular estica (bem mais leve para a placa de video)
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	win.content_scale_size = Vector2i(int(tam_nativo.x * r), int(tam_nativo.y * r))
	bloco.usar_simples(simples)
	Engine.max_fps = limites[lim_i]
	b_res.text = "  Resolucao %d%%  " % int(r * 100)
	b_chao.text = "  Chao: %s  " % ("simples" if simples else "8 camadas")
	b_anim.text = "  Anim: %s  " % anims[anim_i]
	b_fps.text = "  Limite: %s  " % ("livre" if limites[lim_i] == 0 else str(limites[lim_i]))

func _ready():
	bloco = preload("res://bloco_terreno.gd").new()
	add_child(bloco)
	await get_tree().process_frame
	# ponto de chegada do servidor em Berneo: x 9070, z 6500 -> dentro do bloco 65: (3950, 1380)
	var lx := 3950.0
	var lz := 1380.0
	var y: float = bloco.altura(lx, lz)
	aranha = (load("res://modelos/aranha.glb") as PackedScene).instantiate()
	add_child(aranha)
	aranha.scale = Vector3.ONE * 0.6 * 0.1
	aranha.position = Vector3(lx * 0.1, y, -lz * 0.1)
	ap = aranha.find_child("AnimationPlayer", true, false)
	ap.play("004_IDL1")
	cam = Camera3D.new()
	cam.far = 2000
	add_child(cam)
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-55, 35, 0)
	add_child(luz)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.76, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	add_child(env)
	_camera()
	# contador de quadros por segundo (para medir o desempenho no celular)
	var tela := CanvasLayer.new()
	add_child(tela)
	fps = Label.new()
	fps.position = Vector2(12, 8)
	fps.add_theme_font_size_override("font_size", 22)
	fps.add_theme_color_override("font_color", Color.WHITE)
	fps.add_theme_color_override("font_outline_color", Color.BLACK)
	fps.add_theme_constant_override("outline_size", 6)
	tela.add_child(fps)
	# botoes do teste de desempenho
	var caixa := VBoxContainer.new()
	caixa.position = Vector2(12, 48)
	caixa.add_theme_constant_override("separation", 12)
	tela.add_child(caixa)
	b_res = _botao(caixa, _trocar_res)
	b_chao = _botao(caixa, _trocar_chao)
	b_anim = _botao(caixa, _trocar_anim)
	b_fps = _botao(caixa, _trocar_limite)
	_aplicar()
	if "--captura" in OS.get_cmdline_user_args():
		_capturar()

func _camera(dist := 2.5, alt := 1.2):
	var alvo := aranha.position + Vector3(0, 0.25, 0)
	cam.position = alvo + Vector3(sin(ang) * dist, alt, cos(ang) * dist)
	cam.look_at(alvo)

func _process(d):
	if fps:
		var r: float = resolucoes[res_i]
		fps.text = "FPS: %d   |  tela %dx%d  |  %s" % [Engine.get_frames_per_second(), int(tam_nativo.x * r), int(tam_nativo.y * r), RenderingServer.get_video_adapter_name()]
	if not "--captura" in OS.get_cmdline_user_args():
		ang += d * 0.3
		_camera()

func _capturar():
	var vistas := [[0.0, 2.5, 1.0], [2.0, 2.5, 1.0], [0.8, 40.0, 25.0], [3.5, 120.0, 90.0]]
	var i := 0
	for v in vistas:
		ang = v[0]
		_camera(v[1], v[2])
		for k in 3:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/mapa_%d.png" % i)
		i += 1
	get_tree().quit()
