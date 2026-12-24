package com.karoslatino;

import android.app.Activity;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;

import androidx.core.content.FileProvider;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Atualizacao do proprio app: procura na release "app" do GitHub um KarosLatino-1.0.N.apk mais novo que o instalado,
 * baixa e abre o instalador do Android (o jogador so toca em Atualizar).
 */
public final class AtualizaApp {
    private static final String RELEASE = "https://api.github.com/repos/Alfreedob/KarosLatinoAndroid/releases/tags/app";
    private static final Pattern NOME = Pattern.compile("KarosLatino-(\\d+)\\.(\\d+)\\.(\\d+)\\.apk", Pattern.CASE_INSENSITIVE);

    public static class Versao {
        public final String nome, url;
        public final long tamanho;
        final long numero;

        Versao(String nome, String url, long tamanho, long numero) {
            this.nome = nome;
            this.url = url;
            this.tamanho = tamanho;
            this.numero = numero;
        }
    }

    private AtualizaApp() {}

    private static long numero(String a, String b, String c) {
        return Long.parseLong(a) * 1_000_000L + Long.parseLong(b) * 1_000L + Long.parseLong(c);
    }

    public static String versaoInstalada(Context ctx) {
        try {
            return ctx.getPackageManager().getPackageInfo(ctx.getPackageName(), 0).versionName;
        }
        catch (Exception e) {
            return "";
        }
    }

    /** Devolve a versao nova, ou null se ja esta na mais nova (ou sem internet). Rodar fora da thread da tela. */
    public static Versao verificar(Context ctx) {
        try {
            Matcher atual = Pattern.compile("(\\d+)\\.(\\d+)\\.(\\d+)").matcher(versaoInstalada(ctx));
            if (!atual.find()) return null;
            long minha = numero(atual.group(1), atual.group(2), atual.group(3));

            JSONObject rel = new JSONObject(new String(Rede.baixar(RELEASE, 10000), "UTF-8"));
            JSONArray assets = rel.optJSONArray("assets");
            if (assets == null) return null;
            Versao melhor = null;
            for (int i = 0; i < assets.length(); i++) {
                JSONObject a = assets.getJSONObject(i);
                Matcher m = NOME.matcher(a.optString("name", ""));
                if (!m.matches()) continue;
                long n = numero(m.group(1), m.group(2), m.group(3));
                if (n > minha && (melhor == null || n > melhor.numero)) {
                    melhor = new Versao(m.group(1) + "." + m.group(2) + "." + m.group(3),
                        a.optString("browser_download_url", ""), a.optLong("size", -1), n);
                }
            }
            return melhor != null && !melhor.url.isEmpty() ? melhor : null;
        }
        catch (Exception e) {
            return null;
        }
    }

    public static File arquivo(Context ctx) {
        File dir = new File(ctx.getFilesDir(), "karos_apk");
        dir.mkdirs();
        return new File(dir, "KarosLatino.apk");
    }

    public static void instalar(Activity act, File apk) {
        Uri uri = FileProvider.getUriForFile(act, act.getPackageName() + ".FileProvider", apk);
        Intent i = new Intent(Intent.ACTION_VIEW);
        i.setDataAndType(uri, "application/vnd.android.package-archive");
        i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
        act.startActivity(i);
    }
}
