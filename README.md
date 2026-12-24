# KarosLatino para Android

App do **Karos Latino** para celular. Ele é baseado no [Winlator](https://github.com/brunodev85/winlator) (LGPL-2.1), que roda o jogo de PC no Android com Wine e Box64.

O jogador instala só o `KarosLatino.apk`. O app:

1. Na primeira vez, instala o sistema, cria o ambiente do jogo e baixa o cliente (as partes listadas em `https://www.karoslatino.com.br/mobile.json`).
2. Toda vez que abre: confere a atualização (o mesmo pacote do launcher do PC, porta 10202), pede login e senha e abre o jogo.

## Como o projeto é montado

Este repositório guarda **só as mudanças do Karos**. O código do Winlator é baixado na hora da compilação, na versão fixada em `karos/UPSTREAM`.

| Pasta | O que tem |
|---|---|
| `karos/src` | Código do app (tela de login, instalação, atualização, AUTH) |
| `karos/res` | Ícone, fundo e layout da tela de login |
| `karos/apply.py` | Transforma o Winlator no KarosLatino (nome, ícone, tela inicial, id `br.com.karos`) |
| `.github/workflows/build.yml` | Compila o APK no GitHub a cada mudança |

## Baixar o APK

Aba **Actions** → última execução de **Gerar APK** que terminou em verde → no fim da página, em **Artifacts**, baixe `KarosLatino-1.0.N`. Vem um `.zip` com o `.apk` dentro.

## Assinatura

O APK é assinado com a chave guardada nos Secrets do repositório: `KAROS_KEYSTORE_B64`, `KAROS_KEYSTORE_PASS`, `KAROS_KEY_ALIAS` e `KAROS_KEY_PASS`. Use sempre a mesma chave; se ela mudar, quem já tem o app instalado não consegue atualizar.

## Licença

As partes do Winlator seguem a LGPL-2.1 (ver o projeto original). O código em `karos/` também é publicado aqui para cumprir a licença.
