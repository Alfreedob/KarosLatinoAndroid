package com.karoslatino;

import androidx.appcompat.app.AppCompatActivity;

import com.winlator.SettingsFragment;
import com.winlator.container.Container;
import com.winlator.container.ContainerManager;
import com.winlator.core.FileUtils;
import com.winlator.core.TarCompressorUtils;
import com.winlator.core.WineInfo;
import com.winlator.core.WineRegistryEditor;
import com.winlator.xenvironment.RootFS;
import com.winlator.xenvironment.RootFSInstaller;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.BufferedInputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.OutputStream;
import java.util.Locale;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.atomic.AtomicLong;
import java.util.concurrent.atomic.AtomicReference;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

/**
 * Tudo que roda em segundo plano: sistema do Winlator, container, download do jogo, atualizacao e AUTH.
 * Os metodos devolvem null quando deu certo, ou a mensagem para mostrar ao jogador.
 */
public class Instalador {
    public interface Progresso { void etapa(String texto, int pct); }

    /** Lista das partes do jogo (zip) e versao do pacote base. Fica no site, publicado pelo PUBLICAR_SITE. */
    public static final String CONFIG_URL = "https://www.karoslatino.com.br/mobile.json";
    public static final String NOME_CONTAINER = "KarosLatino";

    private final AppCompatActivity act;
    private final Progresso prog;
    private Container container;
    private String token;          // token de entrada do ultimo AUTH2 (vai como 2o argumento do AMo.exe)

    /** Argumentos do jogo: "alpha <token>" (servidor antigo: "alpha Test"). Cada token serve para uma entrada. */
    public String argumentosJogo() {
        String t = token;
        token = null;
        return "alpha " + (t != null ? t : "Test");
    }

    public Instalador(AppCompatActivity act, Progresso prog) {
        this.act = act;
        this.prog = prog;
    }

    public Container getContainer() { return container; }

    public File getPastaJogo() {
        return new File(container.getRootDir(), ".wine/drive_c/KarosLatino");
    }

    public String prepararTudo() {
        try {
            prog.etapa("Preparando...", -1);
            instalarSistema();
            if (!acharOuCriarContainer()) return "Nao consegui preparar o sistema do jogo. Toque em TENTAR DE NOVO.";
            String e = baixarJogoSePreciso();
            if (e != null) return e;
            return null;
        }
        catch (Throwable t) {
            return "Erro ao preparar: " + t.getMessage();
        }
    }

    // ------------------------------------------------------------------ 1. sistema (igual ao RootFSInstaller)

    private void instalarSistema() {
        RootFS rootFS = RootFS.find(act);
        if (rootFS.isValid() && rootFS.getVersion() >= RootFSInstaller.LATEST_VERSION) return;

        prog.etapa("Instalando arquivos do sistema (so na 1a vez)...", 0);
        final CountDownLatch feito = new CountDownLatch(1);
        act.runOnUiThread(() -> {
            SettingsFragment.resetPreferenceVersions(act);
            feito.countDown();
        });
        try { feito.await(); } catch (InterruptedException ignored) {}

        File rootDir = rootFS.getRootDir();
        limparRootDir(rootDir);
        final long total = TarCompressorUtils.getContentLength(TarCompressorUtils.Type.ZSTD, act, RootFSInstaller.FILENAME, rootDir);
        final AtomicLong feitoBytes = new AtomicLong();
        boolean ok = TarCompressorUtils.extract(TarCompressorUtils.Type.ZSTD, act, RootFSInstaller.FILENAME, rootDir, (file, size) -> {
            if (size > 0 && total > 0) {
                long t = feitoBytes.addAndGet(size);
                prog.etapa("Instalando arquivos do sistema (so na 1a vez)...", (int)(t * 100 / total));
            }
            return file;
        });
        if (!ok) throw new RuntimeException("falha ao instalar os arquivos do sistema");
        rootFS.createRFSVersionFile(RootFSInstaller.LATEST_VERSION);

        // mesma regra do RootFSInstaller: containers antigos atualizam o wineprefix na proxima abertura
        ContainerManager manager = new ContainerManager(act);
        for (Container c : manager.getContainers()) {
            String rfsVersion = c.getExtra("rfsVersion");
            if (!rfsVersion.isEmpty() && WineInfo.isMainWineVersion(c.getWineVersion()) &&
                Short.parseShort(rfsVersion) <= RootFSInstaller.UPDATE_WINEPREFIX_VERSION) {
                c.putExtra("wineprefixNeedsUpdate", "t");
            }
            c.putExtra("rfsVersion", null);
            c.saveData();
        }
    }

    private static void limparRootDir(File rootDir) {
        if (!rootDir.isDirectory()) {
            rootDir.mkdirs();
            return;
        }
        File[] files = rootDir.listFiles();
        if (files == null) return;
        for (File f : files) {
            if (f.isDirectory() && f.getName().equals("home")) continue;
            if (f.isDirectory() && f.getName().equals("opt")) {
                File[] opt = f.listFiles();
                if (opt != null) for (File o : opt) if (!o.getName().equals("installed-wine")) FileUtils.delete(o);
                continue;
            }
            FileUtils.delete(f);
        }
    }

    // ------------------------------------------------------------------ 2. container

    private boolean acharOuCriarContainer() throws Exception {
        ContainerManager manager = new ContainerManager(act);
        for (Container c : manager.getContainers()) {
            if ("1".equals(c.getExtra("karos"))) {
                container = c;
                return true;
            }
        }
        prog.etapa("Criando o ambiente do jogo...", -1);
        JSONObject data = new JSONObject();
        data.put("name", NOME_CONTAINER);
        final AtomicReference<Container> criado = new AtomicReference<>();
        final CountDownLatch feito = new CountDownLatch(1);
        act.runOnUiThread(() -> manager.createContainerAsync(data, c -> {
            criado.set(c);
            feito.countDown();
        }));
        feito.await();
        container = criado.get();
        if (container == null) return false;
        container.putExtra("karos", "1");
        container.saveData();
        return true;
    }

    // ------------------------------------------------------------------ 3. jogo (partes .zip independentes)

    private File arquivoBase() { return new File(getPastaJogo(), "gmxp-cfg/mobile_base.txt"); }

    private String baixarJogoSePreciso() {
        File pasta = getPastaJogo();
        File base = arquivoBase();
        if (new File(pasta, "AMo.exe").isFile() && base.isFile()) return null;

        prog.etapa("Buscando informacoes do download...", -1);
        JSONObject cfg;
        try {
            cfg = new JSONObject(new String(Rede.baixar(CONFIG_URL, 15000), "UTF-8"));
        }
        catch (Exception e) {
            return "Sem conexao com o site do Karos Latino. Verifique a internet e toque em TENTAR DE NOVO.";
        }
        JSONArray partes = cfg.optJSONArray("partes");
        if (partes == null || partes.length() == 0) return "Download do jogo ainda nao disponivel. Tente mais tarde.";
        String versao = cfg.optString("cliente_versao", "1");

        long total = 0;
        for (int i = 0; i < partes.length(); i++) total += partes.optJSONObject(i).optLong("tamanho", 0);
        long livre = act.getFilesDir().getUsableSpace();
        long precisa = (long)(total * 2.2) + (300L << 20);
        if (total > 0 && livre < precisa) {
            return String.format(Locale.US, "Pouco espaco no celular: precisa de %.1f GB livres (tem %.1f GB).", precisa / 1e9, livre / 1e9);
        }

        File tmpDir = new File(act.getFilesDir(), "karos_download");
        tmpDir.mkdirs();
        File feitas = new File(tmpDir, "partes_ok.txt");
        String ok = feitas.isFile() ? FileUtils.readString(feitas) : "";
        if (!ok.startsWith("v=" + versao + "\n")) {           // versao nova do pacote: comeca do zero
            FileUtils.delete(pasta);
            FileUtils.clear(tmpDir);
            ok = "v=" + versao + "\n";
            FileUtils.writeString(feitas, ok);
        }
        pasta.mkdirs();

        try {
            for (int i = 0; i < partes.length(); i++) {
                JSONObject p = partes.getJSONObject(i);
                String marca = "p" + i + "\n";
                if (ok.contains(marca)) continue;
                String rotulo = "Baixando o jogo: parte " + (i + 1) + " de " + partes.length();
                File zip = new File(tmpDir, "parte" + i + ".zip");
                Rede.baixarArquivo(p.getString("url"), zip, p.optLong("tamanho", -1), (feito, tam) ->
                    prog.etapa(rotulo + String.format(Locale.US, " (%d / %d MB)", feito >> 20, tam >> 20), tam > 0 ? (int)(feito * 100 / tam) : -1));
                String sha = p.optString("sha256", "");
                if (!sha.isEmpty()) {
                    prog.etapa("Conferindo a parte " + (i + 1) + "...", -1);
                    if (!sha.equalsIgnoreCase(Atualizador.shaArquivo(zip))) {
                        zip.delete();
                        return "A parte " + (i + 1) + " veio corrompida. Toque em TENTAR DE NOVO para baixar outra vez.";
                    }
                }
                descompactar(zip, pasta, "Instalando: parte " + (i + 1) + " de " + partes.length());
                zip.delete();
                ok += marca;
                FileUtils.writeString(feitas, ok);
            }
        }
        catch (IOException e) {
            return "O download parou (" + e.getMessage() + "). Toque em TENTAR DE NOVO: continua de onde parou.";
        }
        catch (org.json.JSONException e) {
            return "Lista de download invalida no site (" + e.getMessage() + ").";
        }

        if (!new File(pasta, "AMo.exe").isFile()) return "O pacote do jogo esta incompleto (falta o AMo.exe).";
        new File(pasta, "gmxp-cfg").mkdirs();
        FileUtils.writeString(base, versao + "\n");
        FileUtils.delete(tmpDir);
        return null;
    }

    private void descompactar(File zip, File destino, String rotulo) throws IOException {
        String raiz = destino.getCanonicalPath() + File.separator;
        long total = zip.length(), lido;
        byte[] buf = new byte[1 << 16];
        try (FileInputStream fin = new FileInputStream(zip);
             ZipInputStream zin = new ZipInputStream(new BufferedInputStream(fin, 1 << 16))) {
            ZipEntry e;
            int ultimo = -1;
            while ((e = zin.getNextEntry()) != null) {
                String nome = e.getName().replace('\\', '/');
                File alvo = new File(destino, nome);
                if (!alvo.getCanonicalPath().startsWith(raiz)) continue;        // caminho com .. : ignora
                if (e.isDirectory()) {
                    alvo.mkdirs();
                    continue;
                }
                alvo.getParentFile().mkdirs();
                try (OutputStream out = new FileOutputStream(alvo)) {
                    int n;
                    while ((n = zin.read(buf)) > 0) out.write(buf, 0, n);
                }
                lido = fin.getChannel().position();
                int pct = total > 0 ? (int)(lido * 100 / total) : -1;
                if (pct != ultimo) {
                    ultimo = pct;
                    prog.etapa(rotulo + "...", pct);
                }
            }
        }
    }

    // ------------------------------------------------------------------ 4. atualizacao + ajustes do celular

    public Atualizador atualizador() { return new Atualizador(getPastaJogo(), prog); }

    public String atualizarJogo(String idioma, boolean preencher) {
        try {
            Atualizador a = new Atualizador(getPastaJogo(), prog);
            String erro = idioma != null ? a.trocarIdioma(idioma) : null;
            if (erro != null) return erro;
            erro = a.atualizar();
            if (erro != null) return erro;
            int modoV = act.getSharedPreferences("karos", android.content.Context.MODE_PRIVATE).getInt("video_modo", 0);
            a.ajustarAMo(modoV != 8 && modoV != 9);        // I/J: laco original do AMo
            a.semSombra(modoV == 7);
            graficosMinimos();
            telaCheia(preencher);
            videoPadrao();
            modoVideo();
            cacheTraducao();
            return null;
        }
        catch (Throwable t) {
            return "Erro na atualizacao: " + t.getMessage();
        }
    }

    /**
     * O AMo.exe e 32 bits: no Wine do Winlator a chave HKCU\Software dele e redirecionada para
     * HKCU\Software\Wow6432Node (por isso so gravar em Software\Karos nao fazia efeito). Grava nas duas.
     */
    private static void karos(WineRegistryEditor reg, String nome, int valor) {
        reg.setDwordValue("Software\\Wow6432Node\\Karos", nome, valor);
        reg.setDwordValue("Software\\Karos", nome, valor);
    }

    /**
     * Graficos: o 1.0.13/1.0.14 gravaram valores que fizeram as letras piscarem e depois o jogo parou de abrir.
     * Ate acharmos a causa, o app NAO grava graficos. Na 1a vez com o 1.0.16 (ou ao "Restaurar configuracoes"),
     * apaga TODA a configuracao do jogo no registro (Software\Karos e Software\Wow6432Node\Karos) e grava so a tela
     * (1024x768 em tela cheia): o jogo recria o resto com o proprio padrao, como numa instalacao nova.
     * Valores do preset mais leve do jogo (tier 4, AMo 0x421694), para quando voltar: Reflection 0 e
     * Shadow/RangeTerrain/LodTerrain/RangeObj/CharCount 2.
     */
    private void graficosMinimos() {
        File marca = new File(getPastaJogo(), "gmxp-cfg/registro_limpo_1016.txt");
        if (marca.isFile()) return;
        limparRegistro();
        FileUtils.writeString(marca, "configuracao do jogo zerada pelo app\n");
    }

    public void limparRegistro() {
        File userReg = new File(container.getRootDir(), ".wine/user.reg");
        try (WineRegistryEditor reg = new WineRegistryEditor(userReg)) {
            reg.removeKey("Software\\Wow6432Node\\Karos", true);
            reg.removeKey("Software\\Karos", true);
        }
        new File(getPastaJogo(), "gmxp-cfg/tela_celular3.txt").delete();      // grava a tela de novo
    }

    /**
     * Tela: 1024x768 em tela cheia de verdade. A tela do Wine (container) fica do mesmo tamanho do jogo, assim o
     * modo tela cheia do jogo funciona (janela sem barra de titulo, estilo 0x90000000 em 0x4238fa). No celular sobra
     * faixa preta dos lados (4:3). Uma vez so (marca tela_celular3.txt); depois o jogador muda no menu do jogo.
     */
    /**
     * Tamanho do jogo: altura 768 (a interface do Karos foi feita para 768 de altura) e largura no formato da tela do
     * celular, para preencher tudo sem barras nem esticar (ex.: 2400x1080 -> 1706x768). preencher=false -> 1024x768.
     */
    public static String tamanhoTela(android.app.Activity act, boolean preencher) {
        if (!preencher) return "1024x768";
        android.util.DisplayMetrics m = new android.util.DisplayMetrics();
        act.getWindowManager().getDefaultDisplay().getRealMetrics(m);
        int w = Math.max(m.widthPixels, m.heightPixels), h = Math.min(m.widthPixels, m.heightPixels);
        if (w <= 0 || h <= 0) return "1024x768";
        int largura = Math.round(768f * w / h);
        largura -= largura % 2;
        largura = Math.max(1024, Math.min(largura, 2048));
        return largura + "x768";
    }

    /**
     * Tela cheia de verdade no tamanho escolhido: a tela do Wine (container) e o jogo ficam do MESMO tamanho, e o jogo
     * em FullScreen. No AMo, WinSize 0..7 sao tamanhos fixos (0 = 1024x768, 1 = 1280x800 ... 7 = 1920x1200, tabela em
     * 0x420bf7); acima de 7 ele usa WinSizeWidth/WinSizeHeight -> 8 = tamanho livre. Refeito quando o tamanho muda.
     */
    private void telaCheia(boolean preencher) {
        String tam = tamanhoTela(act, preencher);
        File marca = new File(getPastaJogo(), "gmxp-cfg/tela_celular4.txt");
        String feito = marca.isFile() ? String.valueOf(FileUtils.readString(marca)).trim() : "";
        if (feito.equals(tam) && tam.equals(container.getScreenSize())) return;
        int x = tam.indexOf('x');
        int w = Integer.parseInt(tam.substring(0, x)), h = Integer.parseInt(tam.substring(x + 1));
        container.setScreenSize(tam);
        container.saveData();
        File userReg = new File(container.getRootDir(), ".wine/user.reg");
        try (WineRegistryEditor reg = new WineRegistryEditor(userReg)) {
            karos(reg, "FullScreen", 1);
            karos(reg, "WinSize", w == 1024 && h == 768 ? 0 : 8);
            karos(reg, "WinSizeWidth", w);
            karos(reg, "WinSizeHeight", h);
        }
        FileUtils.writeString(marca, tam);
    }

    /**
     * Video do Winlator sempre no padrao que funcionou (DXVK + Vortek, Present Mode Mailbox), a cada JOGAR: nos testes
     * WineD3D/Turnip/Immediate deram pisca ou travamento, e um ajuste esquecido no menu do Winlator nao deve ficar.
     */
    /**
     * Box64 DynaCache: guarda no celular o codigo ja traduzido (x86 -> ARM). No box64 do Winlator o padrao e so LER o
     * cache (2) e nunca grava; com 1 ele grava na 1a abertura e as proximas pulam boa parte da traducao (26.12: a
     * carga do jogo levava ~105 s, o resto da abertura ~10 s). Limite de 1 GB.
     */
    private void cacheTraducao() {
        com.winlator.core.EnvVars ev = new com.winlator.core.EnvVars(container.getEnvVars());
        if ("1".equals(ev.get("BOX64_DYNACACHE")) && "1024".equals(ev.get("BOX64_DYNACACHE_LIMIT"))) return;
        ev.put("BOX64_DYNACACHE", "1");
        ev.put("BOX64_DYNACACHE_LIMIT", "1024");
        container.setEnvVars(ev.toString());
        container.saveData();
    }

    /** Versao do padrao de video: subir quando mudar o padrao, para aplicar uma vez em todos os celulares. */
    private static final int VIDEO_VERSAO = 2;

    /**
     * Video do Winlator: WineD3D (com DXVK o jogo abria e travava em "o app nao esta respondendo" no celular do
     * Alfredo, 26.12) + driver Vulkan padrao, sem configuracoes extras. Aplicado UMA vez por VIDEO_VERSAO; depois
     * respeita o que o jogador mudar em configuracoes (antes forcava DXVK a cada JOGAR e desfazia a troca).
     */
    private void videoPadrao() {
        android.content.SharedPreferences p = act.getSharedPreferences("karos", android.content.Context.MODE_PRIVATE);
        if (p.getInt("video_versao", 0) >= VIDEO_VERSAO) return;
        String driver = com.winlator.container.GraphicsDrivers.DEFAULT_VULKAN_DRIVER + "," + com.winlator.container.GraphicsDrivers.DEFAULT_OPENGL_DRIVER;
        container.setGraphicsDriver(driver);
        container.setDXWrapper(com.winlator.container.DXWrappers.WINED3D);
        container.setGraphicsDriverConfig("");
        container.setDXWrapperConfig("");
        container.saveData();
        p.edit().putInt("video_versao", VIDEO_VERSAO).apply();
    }

    /** Modos de video para teste (toque longo em JOGAR). As letras do jogo sao desenhadas pelo GDI (CreateFontA,
     *  ExtTextOutA numa DIB, GetDIBits) e copiadas para texturas do D3D9: no mapa ha muito texto mudando (nomes,
     *  chat, dano) e e ai que pisca/pesa. Cada modo muda uma coisa para achar a causa. */
    public static final String[] MODOS = {
        "A - Padrao (WineD3D)",
        "B - WineD3D sem CSMT (envio sincrono)",
        "C - B + letras sem suavizacao",
        "D - WineD3D com renderizador Vulkan",
        "E - DXVK",
        "F - A + fonte do proprio jogo (D3DX9 nativo)",
        "G - E + fonte do proprio jogo (D3DX9 nativo)",
        "H - A + letras sem sombra",
        "I - A + laco ORIGINAL do jogo (pode travar sem tocar)",
        "J - I + tela so redesenha quando muda (como no inicio)",
    };

    /** Aplica o modo escolhido quando ele muda (pref video_modo, 0..4). */
    private void modoVideo() {
        android.content.SharedPreferences p = act.getSharedPreferences("karos", android.content.Context.MODE_PRIVATE);
        int modo = p.getInt("video_modo", 0);
        if (p.getInt("video_modo_feito", -1) == modo) return;
        switch (modo) {
            case 1: case 2:
                container.setDXWrapper(com.winlator.container.DXWrappers.WINED3D);
                container.setDXWrapperConfig("csmt=0");
                break;
            case 3:
                container.setDXWrapper(com.winlator.container.DXWrappers.WINED3D);
                container.setDXWrapperConfig("renderer=vulkan");
                break;
            case 4: case 6:
                container.setDXWrapper(com.winlator.container.DXWrappers.DXVK);
                container.setDXWrapperConfig("");
                break;
            default:
                container.setDXWrapper(com.winlator.container.DXWrappers.WINED3D);
                container.setDXWrapperConfig("");
        }
        container.saveData();
        File userReg = new File(container.getRootDir(), ".wine/user.reg");
        try (WineRegistryEditor reg = new WineRegistryEditor(userReg)) {
            if (modo == 2) {
                reg.setStringValue("Control Panel\\Desktop", "FontSmoothing", "0");
                reg.setDwordValue("Control Panel\\Desktop", "FontSmoothingType", 0);
            } else {                                   // volta ao padrao do Wine
                reg.removeValue("Control Panel\\Desktop", "FontSmoothing");
                reg.removeValue("Control Panel\\Desktop", "FontSmoothingType");
            }
            // As letras do jogo sao do ID3DXFont (D3DXCreateFontIndirectA, d3dx9_40). O Wine usa a copia DELE
            // (builtin); o jogo traz a D3DX9_40.dll original da Microsoft na pasta. F/G mandam usar a original.
            if (modo == 5 || modo == 6) reg.setStringValue("Software\\Wine\\DllOverrides", "d3dx9_40", "native,builtin");
            else reg.removeValue("Software\\Wine\\DllOverrides", "d3dx9_40");
        }
        p.edit().putInt("video_modo_feito", modo).apply();
    }

    // ------------------------------------------------------------------ 5. AUTH (porta 10200)

    /** Cadastro pela mesma API do site (api.php?p=register). */
    public static String cadastrar(String login, String senha, String email) {
        try {
            JSONObject corpo = new JSONObject();
            corpo.put("login", login);
            corpo.put("password", senha);
            corpo.put("email", email);
            JSONObject r = Rede.postJson("https://www.karoslatino.com.br/api.php?p=register", corpo);
            if (r.optBoolean("ok", false)) return null;
            String e = r.optString("error", "");
            return e.isEmpty() ? "Nao foi possivel criar a conta." : e;
        }
        catch (Exception e) {
            return "Nao foi possivel falar com o servidor. Verifique a internet e tente de novo.";
        }
    }

    public String autorizar(String login, String senha) {
        prog.etapa("Entrando...", -1);
        String ip = new Atualizador(getPastaJogo(), prog).ipServidor();
        if (ip.isEmpty()) return "Falta o endereco do servidor. Reinstale o jogo.";
        String resp;
        try {
            resp = Rede.auth(ip, login, senha);
        }
        catch (IOException e) {
            return "Servidor fora do ar ou sem internet (" + e.getMessage() + ").";
        }
        if (resp.toUpperCase(Locale.ROOT).startsWith("OK")) {
            String[] p = resp.trim().split("\\s+");
            token = p.length >= 3 && p[2].matches("[a-z0-9]{8,16}") ? p[2] : null;
            return null;
        }
        return "Entrada recusada: " + resp;
    }
}
