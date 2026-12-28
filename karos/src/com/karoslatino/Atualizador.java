package com.karoslatino;

import com.winlator.core.FileUtils;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.RandomAccessFile;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.net.URLEncoder;
import java.security.MessageDigest;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;

/**
 * Mesma atualizacao do ENTRAR.exe (http://IP:10202/manifest.json), agora dentro do app, e os ajustes do celular
 * no AMo.exe (botao da loja e "rodar sem toque"). Regras iguais as do tools/update_client.py do PC.
 */
public class Atualizador {
    private static final int PORTA_ATUALIZACAO = 10202;
    private static final String[] SITE_IP = {"https://www.karoslatino.com.br/servidor.txt", "http://www.karoslatino.com.br/servidor.txt"};

    private final File raiz;
    private final Instalador.Progresso prog;

    public Atualizador(File raiz, Instalador.Progresso prog) {
        this.raiz = raiz;
        this.prog = prog;
    }

    // ------------------------------------------------------------------ endereco do servidor

    public String ipServidor() {
        File f = new File(raiz, "servidor.txt");
        return f.isFile() ? FileUtils.readString(f).trim() : "";
    }

    /** O endereco oficial fica no site; se mudou, grava em servidor.txt e na weberforclntv2.dll. */
    private String sincronizarIp(String atual) {
        String novo = null;
        for (String url : SITE_IP) {
            try {
                novo = new String(Rede.baixar(url, 5000), "US-ASCII").trim().split("\\s+")[0];
                break;
            }
            catch (Exception ignored) {}
        }
        if (novo == null || novo.equals(atual) || !ipPublico(novo)) return atual;
        try {
            File dll = arquivo("weberforclntv2.dll");
            byte[] d = FileUtils.read(dll);
            int hit = -1, n = 0;
            for (int i = 0; i + 11 <= d.length; i++) {
                if ((d[i] & 0xff) == 0xc7 && d[i + 1] == 0x04 && d[i + 2] == 0x24 && (d[i + 7] & 0xff) == 0xff &&
                    d[i + 8] == 0x15 && (d[i + 6] & 0xff) >= 1 && (d[i + 6] & 0xff) < 255) {
                    hit = i;
                    n++;
                }
            }
            if (n != 1) return atual;
            byte[] q = InetAddress.getByName(novo).getAddress();
            File bak = new File(dll.getPath() + ".ip.bak");
            if (!bak.isFile()) FileUtils.copy(dll, bak);
            for (int k = 0; k < 4; k++) d[hit + 3 + k] = q[3 - k];
            FileUtils.write(dll, d);
            FileUtils.writeString(new File(raiz, "servidor.txt"), novo + "\n");
            return novo;
        }
        catch (Exception e) {
            return atual;
        }
    }

    private static boolean ipPublico(String s) {
        if (!s.matches("\\d{1,3}(\\.\\d{1,3}){3}")) return false;
        try {
            InetAddress a = InetAddress.getByName(s);
            if (!(a instanceof Inet4Address)) return false;
            byte[] q = a.getAddress();
            int b0 = q[0] & 0xff, b1 = q[1] & 0xff;
            return !(b0 == 0 || b0 == 10 || b0 == 127 || b0 >= 224 || (b0 == 192 && b1 == 168) || (b0 == 172 && b1 >= 16 && b1 < 32));
        }
        catch (Exception e) {
            return false;
        }
    }

    // ------------------------------------------------------------------ atualizacao

    private static class Job {
        String rel, sha;
        File dst, root, temp;
        long size;
    }

    public String atualizar() throws Exception {
        prog.etapa("Verificando atualizacao...", -1);
        String ip = ipServidor();
        if (ip.isEmpty()) return "Falta o arquivo servidor.txt do jogo. Reinstale o jogo.";
        ip = sincronizarIp(ip);

        File cfg = new File(raiz, "gmxp-cfg");
        File buildFile = new File(cfg, "build.txt");
        String lang = ler(new File(cfg, "current_lang.txt"));
        if (lang.isEmpty()) lang = "pt";
        String local = ler(buildFile);
        File pending = new File(cfg, "lang_pending");
        String base = "http://" + ip + ":" + PORTA_ATUALIZACAO;

        JSONObject manifest;
        try {
            manifest = new JSONObject(new String(Rede.baixar(base + "/manifest.json", 8000), "UTF-8"));
        }
        catch (Exception e) {
            return null;                                   // sem servidor de atualizacao: entra com o que tem
        }
        String build = manifest.optString("build", "").trim();
        JSONArray files = manifest.optJSONArray("files");
        if (build.isEmpty() || files == null) return null;
        boolean temLista = arquivo("CheckFileListW.ten").isFile();
        if (build.equals(local) && !pending.exists() && temLista) return null;

        String langPrefix = "gmxp-cfg/lang-" + lang + "/";
        HashSet<String> langRel = new HashSet<>();
        for (int i = 0; i < files.length(); i++) {
            String p = caminho(files.optJSONObject(i));
            if (p.toLowerCase(Locale.ROOT).startsWith("gmxp-cfg/lang-")) {
                int cut = p.indexOf('/', "gmxp-cfg/lang-".length());
                if (cut > 0) langRel.add(p.substring(cut + 1).toLowerCase(Locale.ROOT));
            }
        }

        List<Job> jobs = new ArrayList<>();
        HashSet<String> enviados = new HashSet<>();
        for (int i = 0; i < files.length(); i++) {
            JSONObject e = files.optJSONObject(i);
            String rel = caminho(e);
            if (e == null || rel.isEmpty()) continue;
            String ruim = inseguro(rel);
            if (!ruim.isEmpty()) return "Pacote de atualizacao invalido: " + rel + " (" + ruim + ")";
            String low = rel.toLowerCase(Locale.ROOT);
            if (excluido(low)) continue;
            if (low.startsWith("tools/") || low.equals("launcher.exe") || low.equals("amo.exe")) continue;
            String rootCopy = null, dstRel = rel;
            if (low.startsWith("gmxp-cfg/lang-")) {
                if (low.startsWith(langPrefix.toLowerCase(Locale.ROOT))) rootCopy = rel.substring(langPrefix.length());
                else {
                    int cut = low.indexOf('/', "gmxp-cfg/lang-".length());
                    if (cut < 0 || !arquivo(rel.substring(0, cut)).isDirectory()) continue;   // idioma que o celular nao tem
                }
            }
            else if (low.startsWith("mobile/")) {
                dstRel = rel.substring("mobile/".length());
                if (dstRel.equalsIgnoreCase("ENTRAR.exe")) continue;      // o app substitui o ENTRAR.exe
            }
            else if (langRel.contains(low)) continue;
            enviados.add(dstRel.toLowerCase(Locale.ROOT));
            if (rootCopy != null) enviados.add(rootCopy.toLowerCase(Locale.ROOT));
            Job j = new Job();
            j.rel = rel;
            j.dst = arquivo(dstRel);
            j.root = rootCopy == null ? null : arquivo(rootCopy);
            j.sha = e.optString("sha256", "").toLowerCase(Locale.ROOT);
            j.size = e.optLong("size", -1);
            boolean precisaDst = !shaArquivo(j.dst).equals(j.sha);
            boolean precisaRoot = j.root != null && (precisaDst || pending.exists() || !j.root.isFile());
            if (precisaDst || precisaRoot) jobs.add(j);
        }

        if (jobs.isEmpty()) {
            escrever(buildFile, build);
            return null;
        }
        long total = 0;
        for (Job j : jobs) if (j.size > 0) total += j.size;

        File temp = new File(cfg, "update_tmp");
        FileUtils.delete(temp);
        try {
            long feito = 0;
            int n = 0;
            for (Job j : jobs) {
                n++;
                if (shaArquivo(j.dst).equals(j.sha)) continue;
                final long antes = feito, tot = total;
                final String rotulo = String.format(Locale.US, "Atualizando para a versao %s (%d de %d)", build, n, jobs.size());
                prog.etapa(rotulo, tot > 0 ? (int)(antes * 100 / tot) : -1);
                temp.mkdirs();
                j.temp = new File(temp, String.valueOf(n));
                Rede.baixarArquivo(base + "/files/" + codificar(j.rel), j.temp, j.size, (f, t) -> {
                    if (tot > 0) prog.etapa(rotulo, (int)((antes + f) * 100 / tot));
                });
                if (!shaArquivo(j.temp).equals(j.sha)) throw new IOException("arquivo corrompido em " + j.rel);
                if (j.size > 0) feito += j.size;
            }
        }
        catch (IOException e) {
            FileUtils.delete(temp);
            return "Falha ao baixar a atualizacao (" + e.getMessage() + "). Verifique a internet e tente de novo.";
        }

        prog.etapa("Aplicando a atualizacao...", -1);
        File backup = new File(new File(cfg, "update_backups"), build.replaceAll("[^A-Za-z0-9._-]", "_"));
        try {
            boolean temRoot = false;
            for (Job j : jobs) if (j.root != null) temRoot = true;
            if (temRoot) escrever(pending, build);
            for (Job j : jobs) {
                if (j.temp != null) trocar(j.temp, j.dst, backup);
                if (j.root != null) trocar(j.dst, j.root, backup);
            }
            removerAntigos(manifest.optJSONArray("removed"), enviados, langRel, backup);
            pending.delete();
            escrever(buildFile, build);
        }
        finally {
            FileUtils.delete(temp);
        }
        return null;
    }

    private void trocar(File src, File dst, File backup) throws IOException {
        if (dst.isFile()) {
            File guardado = new File(backup, relativo(dst));
            guardado.getParentFile().mkdirs();
            copiar(dst, guardado);
        }
        dst.getParentFile().mkdirs();
        copiar(src, dst);
    }

    private void removerAntigos(JSONArray removidos, HashSet<String> enviados, HashSet<String> langRel, File backup) throws IOException {
        if (removidos == null) return;
        for (int i = 0; i < removidos.length(); i++) {
            JSONObject e = removidos.optJSONObject(i);
            String rel = caminho(e);
            if (e == null || rel.isEmpty() || !inseguro(rel).isEmpty()) continue;
            String low = rel.toLowerCase(Locale.ROOT);
            if (excluido(low) || enviados.contains(low) || langRel.contains(low) || low.startsWith("gmxp-cfg/lang-")) continue;
            String sha = e.optString("sha256", "").toLowerCase(Locale.ROOT);
            File alvo = arquivo(rel);
            if (sha.length() != 64 || !alvo.isFile() || !shaArquivo(alvo).equals(sha)) continue;
            File guardado = new File(backup, relativo(alvo));
            guardado.getParentFile().mkdirs();
            copiar(alvo, guardado);
            alvo.delete();
        }
    }

    // arquivos do proprio celular / gerados / sobras (update_rules.py)
    private static final String[] USER_FILES = {"gmxp-cfg/launcher/settings.json", "gmxp-cfg/current_lang.txt",
        "gmxp-cfg/devpanel.json", "gmxp-cfg/client_ready", "gmxp-cfg/stacks_unpatched", "gmxp-cfg/build.txt",
        "gmxp-cfg/lang_pending", "servidor.txt", "gmxp-cfg/mobile_base.txt", "gmxp-cfg/graficos_celular.txt"};
    private static final String[] GENERATED_DIRS = {"gmxp-cfg/_root_backup", "gmxp-cfg/update_backups", "gmxp-cfg/update_tmp",
        "gmxp-cfg/launcher", "shot", "__pycache__"};
    private static final String[] JUNK_ENDS = {".log", ".log.old", ".bak", ".orig", ".tmp", ".old", ".pyc", ".cashdec"};

    private static boolean excluido(String low) {
        for (String f : USER_FILES) if (low.equals(f)) return true;
        String[] partes = low.split("/");
        for (String d : GENERATED_DIRS) {
            if (low.equals(d) || low.startsWith(d + "/")) return true;
            if (d.indexOf('/') < 0) for (String p : partes) if (p.equals(d)) return true;
        }
        String nome = partes[partes.length - 1];
        for (String j : JUNK_ENDS) if (nome.endsWith(j)) return true;
        return nome.equals("thumbs.db") || nome.equals("desktop.ini");
    }

    private static String inseguro(String rel) {
        if (rel.isEmpty()) return "caminho vazio";
        if (rel.startsWith("/") || rel.startsWith("\\") || (rel.length() > 1 && rel.charAt(1) == ':')) return "caminho absoluto";
        for (String p : rel.split("/", -1)) if (p.isEmpty() || p.equals(".") || p.equals("..")) return "caminho com ..";
        for (char c : new char[]{'<', '>', ':', '"', '|', '?', '*', '\\', '\0'}) if (rel.indexOf(c) >= 0) return "caractere invalido";
        return "";
    }

    private static String caminho(JSONObject e) {
        if (e == null) return "";
        String p = e.optString("path", "").replace('\\', '/');
        while (p.startsWith("/")) p = p.substring(1);
        return p;
    }

    private static String codificar(String rel) throws IOException {
        StringBuilder sb = new StringBuilder();
        for (String p : rel.split("/")) {
            if (sb.length() > 0) sb.append('/');
            sb.append(URLEncoder.encode(p, "UTF-8").replace("+", "%20"));
        }
        return sb.toString();
    }

    /** O Windows nao diferencia maiusculas; o Android sim. Reaproveita o nome que ja existe na pasta. */
    private File arquivo(String rel) {
        File atual = raiz;
        for (String parte : rel.replace('\\', '/').split("/")) {
            File exato = new File(atual, parte);
            if (!exato.exists()) {
                String[] nomes = atual.list();
                if (nomes != null) {
                    for (String n : nomes) {
                        if (n.equalsIgnoreCase(parte)) {
                            exato = new File(atual, n);
                            break;
                        }
                    }
                }
            }
            atual = exato;
        }
        return atual;
    }

    private String relativo(File f) {
        String r = raiz.getAbsolutePath(), p = f.getAbsolutePath();
        return p.startsWith(r) ? p.substring(r.length()).replaceAll("^/+", "") : f.getName();
    }

    // ------------------------------------------------------------------ idioma

    public static final String[][] IDIOMAS = {{"pt", "Português"}, {"es", "Español"}, {"en", "English"}, {"fr", "Français"},
        {"de", "Deutsch"}, {"pl", "Polski"}, {"tr", "Türkçe"}, {"ru", "Русский"}};

    public String idiomaAtual() {
        String l = ler(new File(raiz, "gmxp-cfg/current_lang.txt"));
        return l.isEmpty() ? "pt" : l;
    }

    public boolean temIdioma(String lang) {
        return arquivo("gmxp-cfg/lang-" + lang + "/AMo.exe").isFile();
    }

    /** Igual ao set_language.py do PC: copia gmxp-cfg/lang-xx para a raiz e grava current_lang.txt. */
    public String trocarIdioma(String lang) throws IOException {
        if (lang.equals(idiomaAtual()) && arquivo("AMo.exe").isFile()) return null;
        File pasta = arquivo("gmxp-cfg/lang-" + lang);
        if (!new File(pasta, "AMo.exe").isFile()) return "Esse idioma nao esta instalado no celular.";
        prog.etapa("Trocando o idioma...", -1);
        copiarPasta(pasta, raiz);
        escrever(new File(raiz, "gmxp-cfg/current_lang.txt"), lang);
        new File(raiz, "gmxp-cfg/lang_pending").delete();
        return null;
    }

    private void copiarPasta(File src, File dst) throws IOException {
        File[] itens = src.listFiles();
        if (itens == null) return;
        for (File f : itens) {
            File alvo = new File(dst, f.getName());
            if (!alvo.exists()) {
                String[] nomes = dst.list();
                if (nomes != null) for (String n : nomes) if (n.equalsIgnoreCase(f.getName())) { alvo = new File(dst, n); break; }
            }
            if (f.isDirectory()) {
                alvo.mkdirs();
                copiarPasta(f, alvo);
            }
            else if (alvo.length() != f.length() || !shaArquivo(alvo).equals(shaArquivo(f))) copiar(f, alvo);
        }
    }

    // ------------------------------------------------------------------ AMo.exe do celular

    private static final long LOJA_OFFSET = 0x3af6d;
    private static final String LOJA_NOVO = "83ec4089e1e8937bfeff8b3decb78d008b8f80840000e81233feff68538083006a006a006a026a006a00508d44241c50e8ddf3060083c4208b8f80840000e83cbe1a008d8f3877000054e8d395200089e1e8dd85feff83c440eb33cccccccccccccccccccccccccccccccccccccccccccccc";
    private static final String LOJA_ANTIGO = "83ec4089e1e8937bfeff8b3decb78d008b8f80840000e81233feff68538083006a006a006a016a006a00508d44241c50e8ddf3060083c4208b8f80840000e83cbe1a008d8f3877000054e8d395200089e1e8dd85feff83c440eb33cccccccccccccccccccccccccccccccccccccccccccccc";
    private static final String LOJA_ORIGINAL = "bb429c000053e8497201008bf885ffeb2c";

    // laco de mensagens (0x6a1368): sempre PeekMessage, sempre desenha, sem Sleep(100) de "inativo"
    private static final long[] ATIVO_OFFSETS = {0x2a1371, 0x2a13dd, 0x2a13cd};
    private static final String[] ATIVO_ANTIGO = {"740a", "741a", "7408"};
    private static final String[] ATIVO_NOVO = {"9090", "9090", "eb08"};
    // 1.0.12/1.0.13 trocavam 0x24f542 (745a -> eb5a) achando que o tier 4 era o grafico alto; e o MAIS LEVE. Desfaz.
    private static final long DESFAZ_OFFSET = 0x24f542;

    /**
     * Teste da piscada (27.12): as letras que piscam sao as de #.DrawType 1.DRAW_TYPE_SHADOW (texto com sombra) nos
     * .Sct da interface. ligar=true troca por 0.DRAW_TYPE_NORMAL (mesmo tamanho) e guarda o original em .sombra;
     * ligar=false devolve o original.
     */
    public void semSombra(boolean ligar) throws IOException {
        File pasta = arquivo("ResUnpak/Interface/IE_Script");
        if (pasta.isDirectory()) semSombra(pasta, ligar);
    }

    private void semSombra(File pasta, boolean ligar) throws IOException {
        File[] fs = pasta.listFiles();
        if (fs == null) return;
        byte[] de = "1.DRAW_TYPE_SHADOW".getBytes("US-ASCII"), para = "0.DRAW_TYPE_NORMAL".getBytes("US-ASCII");
        for (File f : fs) {
            if (f.isDirectory()) { semSombra(f, ligar); continue; }
            if (!f.getName().toLowerCase(java.util.Locale.ROOT).endsWith(".sct")) continue;
            File orig = new File(f.getPath() + ".sombra");
            if (!ligar) {
                if (orig.isFile()) {
                    java.nio.file.Files.copy(orig.toPath(), f.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING);
                    orig.delete();
                }
                continue;
            }
            byte[] b = java.nio.file.Files.readAllBytes(f.toPath());
            boolean mudou = false;
            for (int i = 0; i + de.length <= b.length; i++) {
                if (b[i] != de[0]) continue;
                boolean ok = true;
                for (int k = 1; k < de.length && ok; k++) ok = b[i + k] == de[k];
                if (!ok) continue;
                System.arraycopy(para, 0, b, i, para.length);
                mudou = true;
            }
            if (!mudou) continue;
            java.nio.file.Files.copy(f.toPath(), orig.toPath(), java.nio.file.StandardCopyOption.REPLACE_EXISTING);   // f ainda e o original
            java.nio.file.Files.write(f.toPath(), b);
        }
    }

    public void ajustarAMo() throws IOException {
        ajustarAMo(true);
    }

    /** laco=false: devolve o laco de mensagens ORIGINAL do AMo (teste da piscada, modos I/J). */
    public void ajustarAMo(boolean laco) throws IOException {
        File exe = arquivo("AMo.exe");
        if (!exe.isFile()) return;
        try (RandomAccessFile f = new RandomAccessFile(exe, "rw")) {
            byte[] novo = hex(LOJA_NOVO), antigo = hex(LOJA_ANTIGO), orig = hex(LOJA_ORIGINAL);
            byte[] atual = lerEm(f, LOJA_OFFSET, novo.length);
            if (atual != null && !igual(atual, 0, novo) && (igual(atual, 0, antigo) || igual(atual, 0, orig))) {
                f.seek(LOJA_OFFSET);
                f.write(novo);
            }
            boolean conhecido = true;
            for (int k = 0; k < ATIVO_OFFSETS.length; k++) {
                byte[] b = lerEm(f, ATIVO_OFFSETS[k], 2);
                if (b == null || !(igual(b, 0, hex(ATIVO_ANTIGO[k])) || igual(b, 0, hex(ATIVO_NOVO[k])))) conhecido = false;
            }
            if (conhecido) {
                for (int k = 0; k < ATIVO_OFFSETS.length; k++) {
                    f.seek(ATIVO_OFFSETS[k]);
                    f.write(hex(laco ? ATIVO_NOVO[k] : ATIVO_ANTIGO[k]));
                }
            }
            byte[] b = lerEm(f, DESFAZ_OFFSET, 2);
            if (b != null && igual(b, 0, hex("eb5a"))) {
                f.seek(DESFAZ_OFFSET);
                f.write(hex("745a"));
            }
        }
    }

    private static byte[] lerEm(RandomAccessFile f, long off, int n) throws IOException {
        if (off + n > f.length()) return null;
        byte[] b = new byte[n];
        f.seek(off);
        f.readFully(b);
        return b;
    }

    // ------------------------------------------------------------------ utilitarios

    public static String shaArquivo(File f) {
        if (f == null || !f.isFile()) return "";
        try (InputStream in = new FileInputStream(f)) {
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            byte[] buf = new byte[1 << 16];
            int n;
            while ((n = in.read(buf)) > 0) md.update(buf, 0, n);
            StringBuilder sb = new StringBuilder();
            for (byte b : md.digest()) sb.append(String.format("%02x", b));
            return sb.toString();
        }
        catch (Exception e) {
            return "";
        }
    }

    private static void copiar(File src, File dst) throws IOException {
        File tmp = new File(dst.getPath() + ".karos_tmp");
        try (InputStream in = new FileInputStream(src); OutputStream out = new FileOutputStream(tmp)) {
            byte[] buf = new byte[1 << 16];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
        }
        if (dst.exists() && !dst.delete()) throw new IOException("nao consegui trocar " + dst.getName());
        if (!tmp.renameTo(dst)) throw new IOException("nao consegui gravar " + dst.getName());
    }

    private static String ler(File f) {
        return f.isFile() ? FileUtils.readString(f).trim() : "";
    }

    private static void escrever(File f, String texto) {
        f.getParentFile().mkdirs();
        FileUtils.writeString(f, texto + "\n");
    }

    private static byte[] hex(String s) {
        byte[] b = new byte[s.length() / 2];
        for (int i = 0; i < b.length; i++) b[i] = (byte)Integer.parseInt(s.substring(i * 2, i * 2 + 2), 16);
        return b;
    }

    private static boolean igual(byte[] data, int off, byte[] quer) {
        if (off + quer.length > data.length) return false;
        for (int i = 0; i < quer.length; i++) if (data[off + i] != quer[i]) return false;
        return true;
    }
}
