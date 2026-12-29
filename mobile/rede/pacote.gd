class_name Pacote
## Leitura e montagem dos pacotes do Karos (mesmo formato do cliente de PC).
## Quadro: u32 BE tamanho (= 6 + dados), categoria, sub, 0, 0, u16 BE sequencia, dados.

static func quadro(cat: int, sub: int, dados: PackedByteArray, seq: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(u32be(6 + dados.size()))
	out.append_array(PackedByteArray([cat & 0xff, sub & 0xff, 0, 0]))
	out.append_array(u16be(seq))
	out.append_array(dados)
	return out

static func u32be(v: int) -> PackedByteArray:
	return PackedByteArray([(v >> 24) & 0xff, (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff])

static func u16be(v: int) -> PackedByteArray:
	return PackedByteArray([(v >> 8) & 0xff, v & 0xff])

static func ler_u32be(b: PackedByteArray, o: int) -> int:
	if o + 4 > b.size():
		return 0
	return (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]

static func ler_u16le(b: PackedByteArray, o: int) -> int:
	if o + 2 > b.size():
		return 0
	return b[o] | (b[o + 1] << 8)

static func ler_u32le(b: PackedByteArray, o: int) -> int:
	if o + 4 > b.size():
		return 0
	return b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24)
