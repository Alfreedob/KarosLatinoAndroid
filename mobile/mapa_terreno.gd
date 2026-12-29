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
		var ob = preload("res://objetos_bloco.gd").new()      # casas, muralhas, arvores + colisao
		add_child(ob)
		ob.position = bl.position
		ob.carregar(mapa, "res://mapa/%s/blocos/%s%d" % [mapa, mapa, int(b["bloco"])])
	return true

## piso em unidades do jogo: o terreno ou um objeto (ponte, escada, chao do castelo) ate 'subida' acima de z
func piso(x: float, y: float, z: float, subida := 12.0):
	var h = altura(x, y)
	var esp := get_world_3d().direct_space_state if is_inside_tree() else null
	if esp == null:
		return h
	var topo := para_godot(x, y, z + subida)
	var q := PhysicsRayQueryParameters3D.create(topo, topo - Vector3(0, 40, 0))
	var r := esp.intersect_ray(q)
	if r.is_empty():
		return h
	var ho: float = r["position"].y / 0.1
	if h == null or ho > h:
		return ho
	return h

## parede entre dois pontos (unidades do jogo), na altura do peito; devolve a normal (x, y do jogo) ou null
func parede(de: Vector3, para: Vector3, raio := 4.0):
	var esp := get_world_3d().direct_space_state if is_inside_tree() else null
	if esp == null:
		return null
	var d := Vector2(para.x - de.x, para.y - de.y)
	if d.length() < 0.001:
		return null
	var fim := para + Vector3(d.normalized().x, d.normalized().y, 0) * raio
	for alt in [9.0, 16.0]:
		var q := PhysicsRayQueryParameters3D.create(para_godot(de.x, de.y, de.z + alt), para_godot(fim.x, fim.y, de.z + alt))
		var r := esp.intersect_ray(q)
		if not r.is_empty():
			var n: Vector3 = r["normal"]
			return Vector2(n.x, -n.z)
	return null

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
