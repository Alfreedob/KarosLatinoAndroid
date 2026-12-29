extends Node3D
## Um bloco de terreno do Karos (pasta gerada por mapa2godot.py). 1 unidade do jogo = 10 cm.
var pasta := ""
const ESCALA := 0.1
var _alt := PackedFloat32Array()

func carregar(p: String) -> void:
	pasta = p
	var info = JSON.parse_string(FileAccess.get_file_as_string(pasta + "/terreno.json"))
	var malha: Node3D = (load(pasta + "/terreno.glb") as PackedScene).instantiate()
	add_child(malha)
	scale = Vector3.ONE * ESCALA
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://terreno.gdshader")
	mat.set_shader_parameter("camadas_a", load(pasta + "/camadas_a.png"))
	mat.set_shader_parameter("camadas_b", load(pasta + "/camadas_b.png"))
	if ResourceLoader.exists(pasta + "/sombra.png"):
		mat.set_shader_parameter("sombra", load(pasta + "/sombra.png"))
	if ResourceLoader.exists(pasta + "/longe.png"):
		mat.set_shader_parameter("longe", load(pasta + "/longe.png"))
		mat.set_shader_parameter("tem_longe", true)
	var reps := [24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0, 24.0]
	var cams: Array = info["camadas"]
	for i in range(min(cams.size(), 8)):
		var t = cams[i]["textura"]
		if t:
			mat.set_shader_parameter("t%d" % i, load(t if String(t).begins_with("res://") else pasta + "/" + t))
		reps[i] = 512.0 / float(cams[i]["repeticao"])
	mat.set_shader_parameter("rep_a", Vector4(reps[0], reps[1], reps[2], reps[3]))
	mat.set_shader_parameter("rep_b", Vector4(reps[4], reps[5], reps[6], reps[7]))
	mat.set_shader_parameter("n_camadas", cams.size())
	for m in malha.find_children("*", "MeshInstance3D", true, false):
		(m as MeshInstance3D).material_override = mat
	var f := FileAccess.open(pasta + "/alturas.bin", FileAccess.READ)
	if f:
		_alt = f.get_buffer(f.get_length()).to_float32_array()

## altura do chao em unidades do jogo, numa posicao local do bloco (0..5120), com interpolacao
func altura_local(x: float, y: float) -> float:
	if _alt.size() < 129 * 129:
		return 0.0
	var fx := clampf(x / 40.0, 0.0, 128.0)
	var fz := clampf(y / 40.0, 0.0, 128.0)
	var c := mini(int(fx), 127)
	var r := mini(int(fz), 127)
	var tx := fx - c
	var tz := fz - r
	return lerpf(lerpf(_alt[r * 129 + c], _alt[r * 129 + c + 1], tx),
		lerpf(_alt[(r + 1) * 129 + c], _alt[(r + 1) * 129 + c + 1], tx), tz)
