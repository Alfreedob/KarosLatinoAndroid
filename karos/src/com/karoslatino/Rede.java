package com.karoslatino;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.FileOutputStream;
import java.net.HttpURLConnection;
import java.net.InetSocketAddress;
import java.net.Socket;
import java.net.URL;
import java.nio.charset.StandardCharsets;

/** Downloads (com continuacao) e o AUTH na porta 10200 - igual ao ENTRAR.exe. */
public final class Rede {
    public interface Andamento { void andou(long feito, long total); }

    private Rede() {}

    private static HttpURLConnection abrir(String url, int timeout, long desde) throws IOException {
        String atual = url;
        for (int i = 0; i < 6; i++) {                     // segue redirecionamentos (GitHub -> servidor de arquivos)
            HttpURLConnection c = (HttpURLConnection)new URL(atual).openConnection();
            c.setConnectTimeout(timeout);
            c.setReadTimeout(Math.max(timeout, 30000));
            c.setInstanceFollowRedirects(false);
            c.setRequestProperty("Cache-Control", "no-cache");
            c.setRequestProperty("User-Agent", "KarosLatino-Android");
            if (desde > 0) c.setRequestProperty("Range", "bytes=" + desde + "-");
            int code = c.getResponseCode();
            if (code >= 300 && code < 400) {
                String loc = c.getHeaderField("Location");
                c.disconnect();
                if (loc == null) throw new IOException("redirecionamento sem destino");
                atual = new URL(new URL(atual), loc).toString();
                continue;
            }
            return c;
        }
        throw new IOException("redirecionamentos demais");
    }

    public static byte[] baixar(String url, int timeout) throws IOException {
        HttpURLConnection c = abrir(url, timeout, 0);
        try {
            if (c.getResponseCode() != 200) throw new IOException("HTTP " + c.getResponseCode());
            try (InputStream in = c.getInputStream()) {
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                byte[] buf = new byte[1 << 16];
                int n;
                while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                return out.toByteArray();
            }
        }
        finally { c.disconnect(); }
    }

    /** Baixa para o arquivo; se ja existe um pedaco, continua dali (Range). */
    public static void baixarArquivo(String url, File destino, long tamanho, Andamento andamento) throws IOException {
        long tem = destino.isFile() ? destino.length() : 0;
        if (tamanho > 0 && tem == tamanho) return;
        if (tamanho > 0 && tem > tamanho) { destino.delete(); tem = 0; }

        HttpURLConnection c = abrir(url, 20000, tem);
        try {
            int code = c.getResponseCode();
            boolean continua = code == 206;
            if (code != 200 && code != 206) throw new IOException("HTTP " + code);
            if (!continua) tem = 0;
            long total = tamanho > 0 ? tamanho : (c.getContentLengthLong() > 0 ? c.getContentLengthLong() + tem : -1);
            try (InputStream in = c.getInputStream(); OutputStream out = new FileOutputStream(destino, continua)) {
                byte[] buf = new byte[1 << 16];
                int n;
                long feito = tem, ultimo = 0;
                while ((n = in.read(buf)) > 0) {
                    out.write(buf, 0, n);
                    feito += n;
                    if (feito - ultimo > (1 << 20)) {
                        ultimo = feito;
                        andamento.andou(feito, total);
                    }
                }
                andamento.andou(feito, total);
            }
        }
        finally { c.disconnect(); }
        if (tamanho > 0 && destino.length() != tamanho) throw new IOException("download incompleto");
    }

    /** POST com JSON; devolve o JSON da resposta (mesmo com erro HTTP, a API responde {"ok":false,"error":...}). */
    public static org.json.JSONObject postJson(String url, org.json.JSONObject corpo) throws IOException {
        HttpURLConnection c = (HttpURLConnection)new URL(url).openConnection();
        try {
            c.setConnectTimeout(10000);
            c.setReadTimeout(30000);
            c.setRequestMethod("POST");
            c.setDoOutput(true);
            c.setRequestProperty("Content-Type", "application/json");
            c.setRequestProperty("User-Agent", "KarosLatino-Android");
            try (OutputStream out = c.getOutputStream()) {
                out.write(corpo.toString().getBytes(StandardCharsets.UTF_8));
            }
            int code = c.getResponseCode();
            InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
            if (in == null) throw new IOException("HTTP " + code);
            ByteArrayOutputStream buf = new ByteArrayOutputStream();
            byte[] b = new byte[8192];
            int n;
            while ((n = in.read(b)) > 0) buf.write(b, 0, n);
            in.close();
            try {
                return new org.json.JSONObject(new String(buf.toByteArray(), StandardCharsets.UTF_8));
            }
            catch (org.json.JSONException e) {
                throw new IOException("resposta invalida (HTTP " + code + ")");
            }
        }
        finally { c.disconnect(); }
    }

    /**
     * AUTH2 (login com token): o servidor responde "OK <role> <token>" e o token vai como 2o argumento do AMo.exe.
     * A conta e escolhida pelo token, nao pelo IP. Servidor antigo responde so "OK": ai faz o AUTH antigo.
     */
    public static String auth(String ip, String login, String senha) throws IOException {
        String r = linha(ip, "AUTH2 " + login + " " + senha);
        if (r.equalsIgnoreCase("OK")) r = linha(ip, "AUTH " + login + " " + senha);
        return r;
    }

    private static String linha(String ip, String comando) throws IOException {
        try (Socket s = new Socket()) {
            s.connect(new InetSocketAddress(ip, 10200), 6000);
            s.setSoTimeout(6000);
            OutputStream out = s.getOutputStream();
            out.write((comando + "\n").getBytes(StandardCharsets.UTF_8));
            out.flush();
            byte[] buf = new byte[256];
            int n = s.getInputStream().read(buf);
            if (n <= 0) throw new IOException("sem resposta");
            return new String(buf, 0, n, StandardCharsets.UTF_8).trim();
        }
    }
}
