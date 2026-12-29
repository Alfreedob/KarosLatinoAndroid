extends Node3D
## Casas, muralhas, arvores e enfeites de um bloco (objetos.json e colisao.bin de obj2godot.py).
## objetos.json: {celula: {modelo: [[base 3x3 por colunas, origem xyz, distancia de visao], ...]}} em metros,
## local ao bloco. Cada modelo de cada celula vira um MultiMeshInstance3D (uma chamada de desenho).
## colisao.bin: triangulos float32 (metros, local ao bloco) -> StaticBody3D para paredes e pisos.

const MODELOS := "res://mapa/%s/objetos/modelos/%s.glb"
const VISAO_MAX := 140.0        # nada alem disso (celular)
const VISAO_PEQUENO := 45.0     # grama, flores, pedrinhas
static var _malhas := {}        # caminho -> Array[Mesh]

static func malhas_do_modelo(caminho: String) -> Array:
	if _malhas.has(caminho):
		return _malhas[caminho]
	var out: Array = []
	if ResourceLoader.exists(caminho):
		var cena: Node = (load(caminho) as PackedScene).instantiate()
		var nome := caminho.get_file().get_basename()
		var vento := nome.begins_with("arv_") or nome.begins_with("n_grass") or nome.begins_with("n_flower") \
			or nome.contains("grass") or nome.contains("strawsheaf")
		for m in cena.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.mesh:
				if vento:
					_por_vento(mi.mesh, nome)
				out.append(mi.mesh)
		cena.free()
	_malhas[caminho] = out
	return out

## folhas (materiais com recorte de transparencia) passam a usar o shader de vento
static func _por_vento(mesh: Mesh, nome: String) -> void:
	var h: float = maxf(mesh.get_aabb().end.y, 0.1)
	var grama := not nome.begins_with("arv_")
	for i in mesh.get_surface_count():
		var mat := mesh.surface_get_material(i) as BaseMaterial3D
		if mat == null or mat.transparency != BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR or mat.albedo_texture == null:
			continue
		var sm := ShaderMaterial.new()
		sm.shader = preload("res://vento.gdshader")
		sm.set_shader_parameter("textura", mat.albedo_texture)
		sm.set_shader_parameter("altura", h)
		sm.set_shader_parameter("forca", 0.09 if grama else 0.03)
		sm.set_shader_parameter("rapidez", 1.3 if grama else 0.9)
		mesh.surface_set_material(i, sm)

func carregar(mapa: String, pasta: String) -> void:
	var p := pasta + "/objetos.json"
	if FileAccess.file_exists(p):
		var dados = JSON.parse_string(FileAccess.get_file_as_string(p))
		if dados is Dictionary:
			for cel in dados:
				for modelo in dados[cel]:
					_grupo(mapa, modelo, dados[cel][modelo])
	_colisao(pasta + "/colisao.bin")

func _grupo(mapa: String, modelo: String, lista: Array) -> void:
	var meshes := malhas_do_modelo(MODELOS % [mapa, modelo])
	if meshes.is_empty():
		return
	var visao := 0.0
	var esc := 0.0           # maior escala das instancias (arvores usam escala 1..14)
	for t in lista:
		visao = maxf(visao, float(t[12]))
		esc = maxf(esc, Vector3(t[0], t[1], t[2]).length())
	var tam := 0.0
	for mesh in meshes:
		tam = maxf(tam, (mesh as Mesh).get_aabb().size.length() * esc)
	if tam < 3.0:
		visao = minf(visao, VISAO_PEQUENO)
	visao = clampf(visao + tam, 20.0, VISAO_MAX)
	for mesh in meshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = lista.size()
		for i in lista.size():
			var t: Array = lista[i]
			mm.set_instance_transform(i, Transform3D(Basis(Vector3(t[0], t[1], t[2]), Vector3(t[3], t[4], t[5]),
				Vector3(t[6], t[7], t[8])), Vector3(t[9], t[10], t[11])))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = visao
		mi.visibility_range_end_margin = 4.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

func _colisao(p: String) -> void:
	if not FileAccess.file_exists(p):
		return
	var f := FileAccess.open(p, FileAccess.READ)
	var v := f.get_buffer(f.get_length()).to_float32_array()
	var pts := PackedVector3Array()
	pts.resize(v.size() / 3)
	for i in pts.size():
		pts[i] = Vector3(v[i * 3], v[i * 3 + 1], v[i * 3 + 2])
	var forma := ConcavePolygonShape3D.new()
	forma.backface_collision = true
	forma.set_faces(pts)
	var corpo := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = forma
	corpo.add_child(cs)
	add_child(corpo)
