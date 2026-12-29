extends RefCounted
## Itens do PC (dados/itens.json, do itemBase.lod_pt) e icones 32 px (telas/arte/icones/<textura>.png, 16 x 16).
## Registro: [nome, textura, linha, coluna, categoria, slot, pilha, nivel, classe, descricao, preco]
static var _d := {}
static var _tex := []
static var _cache := {}
static var _icon := {}

static func _carregar():
	if not _d.is_empty():
		return
	var j = JSON.parse_string(FileAccess.get_file_as_string("res://dados/itens.json")) if FileAccess.file_exists("res://dados/itens.json") else null
	if j is Dictionary:
		_d = j["itens"]
		_tex = j["tex"]
	else:
		_d = {"0": ["", 0, 0, 0, 0, 0, 1, 0, 0, "", 0]}

static func info(id: int) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	_carregar()
	var r = _d.get(str(id))
	var out := {}
	if r == null:
		out = {"nome": "Ouro" if id == 999999 else "Item %d" % id, "cat": 0, "slot": 0, "pilha": 1, "nivel": 0, "classe": 0, "desc": "", "preco": 0}
	else:
		out = {"nome": r[0], "tex": r[1], "lin": r[2], "col": r[3], "cat": r[4], "slot": r[5], "pilha": r[6], "nivel": r[7],
			"classe": r[8], "desc": r[9], "preco": r[10]}
	_cache[id] = out
	return out

static func icone(id: int) -> Texture2D:
	if _icon.has(id):
		return _icon[id]
	var i := info(id)
	var t: Texture2D = null
	if i.has("tex") and int(i["tex"]) < _tex.size():
		var p := "res://telas/arte/icones/%s.png" % _tex[int(i["tex"])]
		if ResourceLoader.exists(p):
			var a := AtlasTexture.new()
			a.atlas = load(p)
			a.region = Rect2(int(i["col"]) * 32, int(i["lin"]) * 32, 32, 32)
			t = a
	_icon[id] = t
	return t

## vestivel: slot de equipamento (1 torso ... 7 arma, 13 bolsa, 26..30 forma)
static func vestivel(id: int) -> bool:
	return int(info(id).get("slot", 0)) > 0
