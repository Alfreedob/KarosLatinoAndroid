extends RefCounted
## Missoes do PC (dados/missoes.json, do quest.lod_pt): id -> {t titulo, k tipo, n nivel, i NPC que da, p anterior,
## f NPC que recebe, o [[bloco, tipo, alvo, qtd, aux]], x exp, g objetivo, d texto de entrega, e texto de conclusao}.
## Tipos de objetivo: 1 matar, 3 coletar, 8 falar, 9 entregar. NPCs e monstros por mapa: dados/mapa_npcs.json.
static var _d := {}
static var _mapas := {}
static var _funcoes := {}
static var _lojas := {}

static func _json(p: String):
	return JSON.parse_string(FileAccess.get_file_as_string(p)) if FileAccess.file_exists(p) else null

static func todas() -> Dictionary:
	if _d.is_empty():
		var j = _json("res://dados/missoes.json")
		_d = j if j is Dictionary else {"0": {}}
	return _d

static func dados(q: int) -> Dictionary:
	return todas().get(str(q), {})

static func mapa(nome: String) -> Dictionary:
	if _mapas.is_empty():
		var j = _json("res://dados/mapa_npcs.json")
		_mapas = j if j is Dictionary else {"": {}}
	return _mapas.get(nome.to_lower(), {"npc": [], "mob": {}})

## [mascara A, mascara B, lista da loja, fala]. A bit 3 conversa, 4 loja, 7 fabricar, 8 fletta, 13 teleporte, 17 armazem;
## B bit 25 correio
static func funcoes(npc: int) -> Array:
	if _funcoes.is_empty():
		var j = _json("res://dados/npc_funcoes.json")
		_funcoes = j if j is Dictionary else {"": []}
	return _funcoes.get(str(npc), [0, 0, 0, ""])

static func loja(lista: int) -> Array:
	if _lojas.is_empty():
		var j = _json("res://dados/lojas.json")
		_lojas = j if j is Dictionary else {"": []}
	return _lojas.get(str(lista), [])

## progresso pronto: todo objetivo chegou na quantidade
static func pronta(q: int, prog: Array) -> bool:
	var info := dados(q)
	for ob in info.get("o", []):
		var b := int(ob[0])
		if b < prog.size() and int(prog[b]) < maxi(1, int(ob[3])):
			return false
	return not info.is_empty()

## missoes que este NPC pode dar agora
static func disponiveis(npc: int, nivel: int, ativas: Dictionary, feitas: Dictionary) -> Array:
	var out := []
	for k in todas():
		var m: Dictionary = _d[k]
		var q := int(k)
		if int(m.get("i", 0)) == npc and int(m.get("n", 0)) <= nivel and not ativas.has(q) and not feitas.has(q):
			var p := int(m.get("p", 0))
			if p == 0 or feitas.has(p):
				out.append(q)
	return out

## texto curto do objetivo com o progresso: "Javali louco 3/10"
static func linha(q: int, prog: Array, nome_npc: Callable) -> String:
	var info := dados(q)
	var partes := []
	for ob in info.get("o", []):
		var b := int(ob[0])
		var v := int(prog[b]) if b < prog.size() else 0
		var alvo: String = nome_npc.call(int(ob[2])) if int(ob[1]) in [1, 8] else Itens_nome(int(ob[2]))
		if int(ob[1]) == 8:
			partes.append("Falar com %s%s" % [alvo, " (ok)" if v >= 1 else ""])
		else:
			partes.append("%s %d/%d" % [alvo, mini(v, int(ob[3])), int(ob[3])])
	return " / ".join(partes)

static func Itens_nome(id: int) -> String:
	return preload("res://rede/itens.gd").info(id)["nome"]

## artesanato (dados/artesanato.json): r {receita: [item, ouro, chance %, [[material, qtd]], grupo, nome]}, npc {npc: [receitas]}
static var _art := {}
static func artesanato() -> Dictionary:
	if _art.is_empty():
		var j = _json("res://dados/artesanato.json")
		_art = j if j is Dictionary else {"r": {}, "npc": {}}
	return _art

## janelas dos NPCs (dados/npc_extras.json): tp, classe, flores, peixe, troca
static var _ext := {}
static func extras() -> Dictionary:
	if _ext.is_empty():
		var j = _json("res://dados/npc_extras.json")
		_ext = j if j is Dictionary else {"tp": {}, "classe": [], "flores": [], "peixe": {}, "troca": {}}
	return _ext
