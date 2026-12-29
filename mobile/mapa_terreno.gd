extends Node3D
## Todos os blocos de um mapa (mapa.json de mapa2godot.py). Coordenadas do jogo: x, y no chao, z altura.
## No Godot: (x * 0.1, z * 0.1, -y * 0.1).
const BLOCO := 5120.0
var blocos := {}          # numero -> bloco_terreno
var nome := ""

func carregar(mapa: String) -> bool:
	nome = mapa
	var p := "res://mapa/%s/mapa.json" % mapa
	if not FileAccess.file_exists(p):
		return false
	var info = JSON.parse_string(FileAccess.get_file_as_string(p))
	for b in info["blocos"]:
		var bl = preload("res://bloco_terreno.gd").new()
		add_child(bl)
		bl.carregar("res://mapa/%s/blocos/%s%d" % [mapa, mapa, int(b["bloco"])])
		bl.position = Vector3(b["coluna"] * BLOCO * 0.1, 0, -b["linha"] * BLOCO * 0.1)
		blocos[int(b["bloco"])] = bl
	return true

## altura do chao (unidades do jogo) em x, y do jogo; null fora dos blocos
func altura(x: float, y: float):
	var col := int(floor(x / BLOCO))
	var lin := int(floor(y / BLOCO))
	var bl = blocos.get(col + 64 * lin)
	if bl == null:
		return null
	return bl.altura_local(x - col * BLOCO, y - lin * BLOCO)

static func para_godot(x: float, y: float, z: float) -> Vector3:
	return Vector3(x * 0.1, z * 0.1, -y * 0.1)
