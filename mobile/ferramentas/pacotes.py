"""Divide o jogo em APK pequeno + pacotes (.pck) que o celular baixa do VPS (ou do GitHub, se o VPS nao tiver).
Roda no GitHub Actions antes de exportar:  python ferramentas/pacotes.py presets   (gera export_presets.cfg)
e depois de exportar:                     python ferramentas/pacotes.py manifesto <pasta dos .pck> <numero>
PACOTES: nome -> pastas. Tudo o que esta nessas pastas sai do APK e vai para o pacote.
apk_minimo.txt: o pacote so serve para APK com version/code >= esse numero (aumentar quando o codigo mudar de
um jeito que os pacotes antigos/novos nao sirvam mais)."""
import sys, os, json, hashlib, re

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(AQUI)
# 'codigo': todo o jogo menos o lancador (telas/atualizar.gd + fundo), para o app se atualizar sem APK novo.
# O lancador so cria o Jogo e abre telas/inicio.tscn - isso nao pode mudar sem aumentar apk_minimo.
PACOTES = {
    'codigo': {'pastas': ['rede', 'telas/arte/botoes', 'telas/arte/janela', 'telas/arte/hud', 'telas/arte/equip'], 'arquivos': [
        'telas/inicio.gd', 'telas/inicio.tscn', 'telas/mundo.gd', 'telas/mundo.tscn', 'telas/joystick.gd', 'telas/botao.gd', 'telas/hud.gd',
        'telas/visual.gd', 'bloco_terreno.gd', 'mapa_terreno.gd', 'objetos_bloco.gd', 'terreno.gdshader', 'vento.gdshader',
        'barra_vida.gdshader',
        'dados/classes.json', 'dados/armas.json'], 'titulo': 'Codigo do jogo'},
    'berneo': {'pastas': ['mapa/berneo'], 'arquivos': [], 'titulo': 'Mapa de Berneo'},
    'asmara': {'pastas': ['mapa/asmara'], 'arquivos': [], 'titulo': 'Mapa de Lupinel'},
    'antcave': {'pastas': ['mapa/Antcave'], 'arquivos': [], 'titulo': 'Caverna das formigas'},
    'tempteroon': {'pastas': ['mapa/Tempteroon'], 'arquivos': [], 'titulo': 'Tempteron'},
    'personagens': {'pastas': ['modelos/personagem', 'modelos/roupa'], 'arquivos': ['dados/roupas.json'],
                    'titulo': 'Personagens e roupas'},
    'npcs': {'pastas': ['modelos/npc'], 'arquivos': ['dados/npcs.json'], 'titulo': 'Monstros e NPCs'},
    'itens': {'pastas': ['telas/arte/icones', 'telas/arte/habilidades'], 'arquivos': ['dados/itens.json', 'dados/missoes.json', 'dados/mapa_npcs.json',
              'dados/npc_funcoes.json', 'dados/lojas.json', 'dados/itens_attr.json', 'dados/artesanato.json', 'dados/npc_extras.json', 'dados/habilidades.json', 'dados/portais.json', 'dados/ambiente.json'], 'titulo': 'Itens, missoes e lojas'},
}
RECURSO = ('.png', '.glb', '.tscn', '.tres', '.gdshader', '.jpg', '.ogg', '.wav', '.gd')
VERSAO_APK = None

def arquivos(p):
    out = []
    for raiz, _d, fs in os.walk(os.path.join(RAIZ, p)):
        for f in fs:
            if f.endswith('.import'):
                continue
            out.append(os.path.relpath(os.path.join(raiz, f), RAIZ).replace(os.sep, '/'))
    return sorted(out)

def presets():
    base = open(os.path.join(RAIZ, 'export_presets.cfg'), encoding='utf-8').read()
    opcoes = base[base.index('[preset.0.options]'):]
    code = re.search(r'version/code=(\d+)', opcoes).group(1)
    nome_v = re.search(r'version/name="([^"]*)"', opcoes).group(1)
    pg = os.path.join(RAIZ, 'project.godot')
    t = open(pg, encoding='utf-8').read()
    open(pg, 'w', encoding='utf-8').write(re.sub(r'config/version="[^"]*"', f'config/version="{nome_v}"', t))
    todos_rec, todos_brutos = [], []
    blocos = []
    for n, (nome, info) in enumerate(PACOTES.items(), 1):
        fs = [f for p in info['pastas'] for f in arquivos(p)] + info['arquivos']
        rec = ['res://' + f for f in fs if f.lower().endswith(RECURSO)]
        brutos = [f for f in fs if not f.lower().endswith(RECURSO)]
        todos_rec += rec; todos_brutos += brutos
        blocos.append(f'''[preset.{n}]

name="pacote_{nome}"
platform="Android"
runnable=false
dedicated_server=false
custom_features=""
export_filter="resources"
export_files=PackedStringArray({", ".join(json.dumps(r) for r in rec)})
include_filter="{",".join(brutos)}"
exclude_filter=""
export_path="../build/pacotes/{nome}.pck"

{opcoes.replace('[preset.0.options]', f'[preset.{n}.options]')}
''')
    apk = f'''[preset.0]

name="Android"
platform="Android"
runnable=true
dedicated_server=false
custom_features=""
export_filter="exclude"
export_files=PackedStringArray({", ".join(json.dumps(r) for r in todos_rec)})
include_filter="*.json,*.bin,*.txt"
exclude_filter="{",".join([p + '/*' for i in PACOTES.values() for p in i['pastas']] + [a for i in PACOTES.values() for a in i['arquivos']])}"
export_path="../build/karos_mobile.apk"

{opcoes}
'''
    open(os.path.join(RAIZ, 'export_presets.cfg'), 'w', encoding='utf-8').write(apk + '\n' + '\n'.join(blocos))
    # a tela de atualizacao precisa saber o version/code deste APK
    a = os.path.join(RAIZ, 'telas', 'atualizar.gd')
    t = open(a, encoding='utf-8').read()
    open(a, 'w', encoding='utf-8').write(re.sub(r'const VERSAO_APK := \d+', f'const VERSAO_APK := {code}', t))
    print('export_presets.cfg:', len(PACOTES), 'pacotes,', len(todos_rec), 'recursos fora do APK; APK version/code', code)

def manifesto(pasta, numero):
    minimo = int(open(os.path.join(AQUI, 'apk_minimo.txt')).read().strip())
    pac = []
    for nome, info in PACOTES.items():
        f = os.path.join(pasta, nome + '.pck')
        d = open(f, 'rb').read()
        pac.append({'nome': nome, 'titulo': info['titulo'], 'arquivo': nome + '.pck', 'tamanho': len(d),
                    'sha256': hashlib.sha256(d).hexdigest(), 'obrigatorio': True})
    m = {'versao': int(numero), 'apk_minimo': minimo, 'pacotes': pac}
    apk = os.path.join(pasta, 'KarosMobile.apk')
    if os.path.exists(apk):
        d = open(apk, 'rb').read()
        cfg = open(os.path.join(RAIZ, 'export_presets.cfg'), encoding='utf-8').read()
        m['apk'] = {'arquivo': 'KarosMobile.apk', 'tamanho': len(d), 'sha256': hashlib.sha256(d).hexdigest(),
                    'code': int(re.search(r'version/code=(\d+)', cfg).group(1)),
                    'nome': re.search(r'version/name="([^"]*)"', cfg).group(1)}
    json.dump(m, open(os.path.join(pasta, 'manifest.json'), 'w'), indent=1)
    print(json.dumps(m, indent=1))

if __name__ == '__main__':
    if sys.argv[1] == 'presets':
        presets()
    elif sys.argv[1] == 'nomes':
        print(' '.join(PACOTES))
    else:
        manifesto(sys.argv[2], sys.argv[3])
