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
		if r.size() > 15:
			out["tipo"] = r[11]; out["comercio"] = r[12]; out["armazem"] = r[13]; out["jogar"] = r[14]; out["venda"] = r[15]
		if r.size() > 16:
			out["grau"] = r[16]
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

## proibicoes como o tooltip do PC (AMo 0x638979): campo [17] 0 comercio e venda, 1 comercio, 2 venda, 3 livre;
## [18] 0 armazem; [28] 1 trofeu (nao joga fora); e os bits da propria peca (registro +145 u16): 1 comercio,
## 2 trofeu, 3 armazem, 4 venda
static func proibido(id: int, rec := PackedByteArray()) -> Dictionary:
	var i := info(id)
	var p := {"comercio": false, "venda": false, "armazem": false, "trofeu": false}
	var c := int(i.get("comercio", 3))
	if c == 0:
		p["comercio"] = true; p["venda"] = true
	elif c == 1:
		p["comercio"] = true
	elif c == 2:
		p["venda"] = true
	if int(i.get("armazem", 1)) == 0:
		p["armazem"] = true
	if int(i.get("jogar", 0)) == 1:
		p["trofeu"] = true
	if rec.size() >= 147:
		var b := rec.decode_u16(145)
		if b & 2: p["comercio"] = true
		if b & 4: p["trofeu"] = true
		if b & 8: p["armazem"] = true
		if b & 16: p["venda"] = true
	return p

## nivel de reforco da peca (registro +7)
static func reforco(rec: PackedByteArray) -> int:
	return rec[7] if rec.size() > 7 and rec[7] < 40 else 0

## atributos de base (itemAttr.lod) por nivel de reforco: [ATQ min, ATQ max, ATQ mag min, max, velocidade, alcance,
## protecao, protecao magica]
static var _attr := {}
static func atributos(id: int, nivel := 0) -> Array:
	if _attr.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://dados/itens_attr.json")) if FileAccess.file_exists("res://dados/itens_attr.json") else null
		_attr = j if j is Dictionary else {"": []}
	var l: Array = _attr.get(str(id), [])
	if l.is_empty():
		return []
	return l[clampi(nivel, 0, l.size() - 1)]

## "Vender este artigo?" como no PC (AMo 0x619934): categoria 9 ou 10, grau (itemBase [37]) acima de 2, ou peca
## reforcada (+0x0f da peca, o reforco) -> pede confirmacao; o resto vende direto
static func raro(id: int, rec := PackedByteArray()) -> bool:
	var i := info(id)
	return int(i.get("cat", 0)) in [9, 10] or int(i.get("grau", 0)) > 2 or reforco(rec) > 0
