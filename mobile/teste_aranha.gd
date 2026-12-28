extends Node3D
# Teste da Etapa 0: abre a aranha convertida, toca animacoes e (em modo captura) salva fotos.
var anims := ["004_IDL1", "007_FMV1", "022_PAT1", "065_FTLS1"]
var aranha: Node3D
var ap: AnimationPlayer

func _ready():
	var cena: PackedScene = load("res://modelos/aranha.glb")
	aranha = cena.instantiate()
	add_child(aranha)
	ap = aranha.find_child("AnimationPlayer", true, false)
	print("animacoes: ", ap.get_animation_list())
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(16, 12, 20)
	cam.look_at(Vector3(0, 4, 0))
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-50, 30, 0)
	add_child(luz)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.7, 0.85)
	env.environment.ambient_light_color = Color(0.6, 0.6, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	if "--captura" in OS.get_cmdline_user_args():
		_capturar()
	else:
		ap.play(anims[0])

func _capturar():
	var i := 0
	for a in anims:
		for t in [0.0, 0.4, 0.8]:
			ap.play(a)
			ap.seek(t, true)
			await get_tree().process_frame
			await get_tree().process_frame
			var img := get_viewport().get_texture().get_image()
			img.save_png("/tmp/cap_%02d_%s_%.1f.png" % [i, a, t])
			i += 1
	get_tree().quit()
