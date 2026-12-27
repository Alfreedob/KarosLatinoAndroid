#!/usr/bin/env python3
"""Transforma o codigo do Winlator (upstream) no app KarosLatino.

Uso: python karos/apply.py <pasta do winlator-app>

O que faz:
 1. Copia o codigo do Karos (karos/src) e os recursos (karos/res: icone, fundo, tela de login).
 2. Manifesto: a tela do Karos vira a tela inicial (o Winlator fica escondido), icone e nome do app.
 3. build.gradle: id do app br.com.karos, versao e assinatura (chave nos Secrets do GitHub).
 4. Troca o caminho interno /data/data/com.winlator -> /data/data/br.com.karos (mesmo tamanho) no codigo nativo,
    no Java e dentro dos pacotes .tzst (sistema Linux, drivers, box64...). Sem isso o Wine nao acha os arquivos.
"""
import io
import os
import re
import shutil
import sys
import tarfile

import zstandard

AQUI = os.path.dirname(os.path.abspath(__file__))
PACOTE = 'br.com.karos'
VELHO = b'/data/data/com.winlator'
NOVO = b'/data/data/' + PACOTE.encode()
assert len(VELHO) == len(NOVO), 'o nome do pacote precisa ter 12 letras (mesmo tamanho de com.winlator)'


def ler(p):
    with open(p, encoding='utf-8') as f:
        return f.read()


def gravar(p, s):
    with open(p, 'w', encoding='utf-8', newline='\n') as f:
        f.write(s)


def trocar_uma(s, velho, novo, onde):
    if velho not in s:
        sys.exit(f'ERRO: nao achei em {onde}: {velho[:80]!r}')
    return s.replace(velho, novo, 1)


def copiar_arvore(src, dst):
    for base, _, nomes in os.walk(src):
        rel = os.path.relpath(base, src)
        os.makedirs(os.path.join(dst, rel), exist_ok=True)
        for n in nomes:
            shutil.copy2(os.path.join(base, n), os.path.join(dst, rel, n))


def manifesto(main):
    p = os.path.join(main, 'AndroidManifest.xml')
    s = ler(p)
    # MainActivity (Winlator) deixa de ser a tela inicial
    m = re.search(r'<activity android:name="com\.winlator\.MainActivity".*?</activity>', s, re.S)
    if not m:
        sys.exit('ERRO: MainActivity nao encontrada no manifesto')
    bloco = re.sub(r'\s*<intent-filter>.*?</intent-filter>', '', m.group(0), flags=re.S)
    s = s[:m.start()] + bloco + s[m.end():]
    karos = '''<activity android:name="com.karoslatino.KarosActivity"
            android:theme="@style/AppThemeFullscreenDark"
            android:exported="true"
            android:launchMode="singleTask"
            android:screenOrientation="sensorLandscape"
            android:windowSoftInputMode="adjustPan|stateHidden"
            android:configChanges="keyboard|keyboardHidden|orientation|screenSize|screenLayout|smallestScreenSize|density|navigation">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>

        '''
    s = trocar_uma(s, '<activity android:name="com.winlator.MainActivity"', karos + '<activity android:name="com.winlator.MainActivity"', 'manifesto')
    s = trocar_uma(s, 'android:icon="@mipmap/ic_launcher"',
                   'android:icon="@mipmap/ic_launcher"\n        android:roundIcon="@mipmap/ic_launcher_round"\n        android:usesCleartextTraffic="true"',
                   'manifesto (icone)')
    s = trocar_uma(s, '<uses-permission android:name="android.permission.INTERNET"/>',
                   '<uses-permission android:name="android.permission.INTERNET"/>\n    <uses-permission android:name="android.permission.REQUEST_INSTALL_PACKAGES"/>',
                   'manifesto (permissao de instalar)')
    s = trocar_uma(s, 'android:authorities="com.winlator.FileProvider"', f'android:authorities="{PACOTE}.FileProvider"', 'manifesto (provider)')
    gravar(p, s)


def gradle(app):
    p = os.path.join(app, 'build.gradle')
    s = ler(p)
    run = int(os.environ.get('GITHUB_RUN_NUMBER', '0'))
    s = trocar_uma(s, "applicationId 'com.winlator'", f"applicationId '{PACOTE}'", 'build.gradle')
    s = re.sub(r'versionCode \d+', f'versionCode {100 + run}', s, count=1)
    s = re.sub(r'versionName "[^"]*"', f'versionName "1.0.{run}"', s, count=1)
    assinatura = '''
    signingConfigs {
        karos {
            def ks = System.getenv("KAROS_KEYSTORE")
            if (ks != null && !ks.isEmpty()) {
                storeFile file(ks)
                storePassword System.getenv("KAROS_KEYSTORE_PASS")
                keyAlias System.getenv("KAROS_KEY_ALIAS")
                keyPassword System.getenv("KAROS_KEY_PASS")
            }
        }
    }

    buildTypes {
        release {
            minifyEnabled true
            proguardFiles getDefaultProguardFile('proguard-android.txt'), 'proguard-rules.pro'
            signingConfig (System.getenv("KAROS_KEYSTORE") ? signingConfigs.karos : signingConfigs.debug)
            ndk {
                abiFilters 'arm64-v8a'
            }
        }
'''
    s = trocar_uma(s, '\n    buildTypes {', assinatura, 'build.gradle (buildTypes)')
    gravar(p, s)


def tela_jogo(main):
    """Ajustes na tela do jogo (Winlator):
    - desenha sempre (RENDERMODE_CONTINUOUSLY): com DXVK o jogo so andava com o dedo na tela, porque a tela so era
      redesenhada quando havia toque (RENDERMODE_WHEN_DIRTY) e o DXVK fica esperando esse quadro terminar;
    - 'Force Fullscreen' ligado quando o app do Karos abre o jogo (extra karos_tela_cheia): estica a janela do jogo
      para a tela toda e esconde a barra de titulo."""
    p = os.path.join(main, 'java', 'com', 'winlator', 'widget', 'XServerView.java')
    gravar(p, trocar_uma(ler(p), 'setRenderMode(RENDERMODE_WHEN_DIRTY);', 'setRenderMode(RENDERMODE_CONTINUOUSLY);', 'XServerView'))
    p = os.path.join(main, 'java', 'com', 'winlator', 'XServerDisplayActivity.java')
    gravar(p, trocar_uma(ler(p),
        'renderer.setForceWindowsFullscreen(shortcut != null && shortcut.getExtra("forceFullscreen", "0").equals("1"));',
        'renderer.setForceWindowsFullscreen((shortcut != null && shortcut.getExtra("forceFullscreen", "0").equals("1")) || getIntent().getBooleanExtra("karos_tela_cheia", false));',
        'XServerDisplayActivity'))
    # tela de carregamento do Karos por cima da tela preta + medicao do tempo (com.karoslatino.Carregando)
    s = ler(p)
    s = trocar_uma(s, '        setupUI();\n\n        Executors.newSingleThreadExecutor()',
                   '        setupUI();\n        try { com.karoslatino.Controles.mostrar(this, xServer, R.id.FLXServerDisplay); } catch (Throwable karosErro) { android.util.Log.e(\"Karos\", \"controles\", karosErro); }\n        try { com.karoslatino.Carregando.mostrar(this, xServer, R.id.FLXServerDisplay); } catch (Throwable karosErro) { android.util.Log.e(\"Karos\", \"carregando\", karosErro); }\n\n        Executors.newSingleThreadExecutor()',
                   'XServerDisplayActivity (Carregando.mostrar)')
    s = trocar_uma(s, '        environment.startEnvironmentComponents();',
                   '        try { com.karoslatino.Carregando.wine(); } catch (Throwable karosErro) { }\n        environment.startEnvironmentComponents();',
                   'XServerDisplayActivity (Carregando.wine)')
    gravar(p, s)


def nome_app(res):
    for base, _, nomes in os.walk(res):
        for n in nomes:
            if n == 'strings.xml':
                p = os.path.join(base, n)
                s = ler(p)
                s2 = re.sub(r'<string name="app_name">[^<]*</string>', '<string name="app_name">KarosLatino</string>', s)
                if s2 != s:
                    gravar(p, s2)


def caminhos_texto(main):
    n = 0
    for pasta in ('cpp', 'java'):
        for base, _, nomes in os.walk(os.path.join(main, pasta)):
            for nome in nomes:
                if not nome.endswith(('.c', '.cpp', '.h', '.hpp', '.java', '.txt')):
                    continue
                p = os.path.join(base, nome)
                with open(p, 'rb') as f:
                    d = f.read()
                if VELHO in d or b'"com.winlator.FileProvider"' in d:
                    d = d.replace(VELHO, NOVO).replace(b'"com.winlator.FileProvider"', f'"{PACOTE}.FileProvider"'.encode())
                    with open(p, 'wb') as f:
                        f.write(d)
                    n += 1
    print(f'  caminhos trocados em {n} arquivos de codigo')


def caminhos_tzst(assets):
    for base, _, nomes in os.walk(assets):
        for nome in sorted(nomes):
            if not nome.endswith('.tzst'):
                continue
            p = os.path.join(base, nome)
            with open(p, 'rb') as f:
                bruto = zstandard.ZstdDecompressor().stream_reader(f).read()
            if VELHO not in bruto:
                continue
            saida = io.BytesIO()
            trocas = 0
            with tarfile.open(fileobj=io.BytesIO(bruto), mode='r:') as tin, \
                 tarfile.open(fileobj=saida, mode='w:', format=tarfile.PAX_FORMAT) as tout:
                for m in tin:
                    dados = None
                    if m.isfile():
                        dados = tin.extractfile(m).read()
                        if VELHO in dados:
                            trocas += dados.count(VELHO)
                            dados = dados.replace(VELHO, NOVO)
                    if (m.issym() or m.islnk()) and VELHO.decode() in m.linkname:
                        m.linkname = m.linkname.replace(VELHO.decode(), NOVO.decode())
                        trocas += 1
                    tout.addfile(m, io.BytesIO(dados) if dados is not None else None)
            comp = zstandard.ZstdCompressor(level=19, threads=-1).compress(saida.getvalue())
            with open(p, 'wb') as f:
                f.write(comp)
            print(f'  {os.path.relpath(p, assets)}: {trocas} trocas')


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    up = os.path.abspath(sys.argv[1])
    app = os.path.join(up, 'app')
    main_ = os.path.join(app, 'src', 'main')
    print('1. codigo e recursos do Karos')
    copiar_arvore(os.path.join(AQUI, 'src'), os.path.join(main_, 'java'))
    copiar_arvore(os.path.join(AQUI, 'res'), os.path.join(main_, 'res'))
    print('2. manifesto')
    manifesto(main_)
    print('3. build.gradle')
    gradle(app)
    nome_app(os.path.join(main_, 'res'))
    tela_jogo(main_)
    print(f'4. caminho interno -> {NOVO.decode()}')
    caminhos_texto(main_)
    caminhos_tzst(os.path.join(main_, 'assets'))
    print('pronto')


if __name__ == '__main__':
    main()
