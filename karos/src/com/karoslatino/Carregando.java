package com.karoslatino;

import android.app.Activity;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;

import com.winlator.xserver.Window;
import com.winlator.xserver.WindowManager;
import com.winlator.xserver.XServer;

import java.util.Locale;

/**
 * Tela de carregamento do Karos por cima da tela preta do Winlator, ate o jogo desenhar o primeiro quadro.
 * Tambem mede quanto tempo leva cada parte da abertura e guarda em prefs "karos" -> "tempos" (mostrado na
 * tela de login na proxima vez).
 *
 * Partes: app (JOGAR ate abrir a tela: atualizacao + login), tela (abrir a tela do Winlator ate ligar o Wine),
 * windows (Wine ligado ate a 1a janela), jogo (1a janela ate a janela do AMo.exe), carga (janela do AMo ate o
 * 1o quadro desenhado).
 */
public final class Carregando {
    private static final long LIMITE_MS = 240_000;   // se nunca reconhecer a janela do jogo, some sozinha

    private static Carregando atual;

    private final Activity act;
    private final SharedPreferences prefs;
    private final long tClique, tAbrir, tCriar;
    private volatile long tWine, tJanela, tJogo, tQuadro;
    private volatile Window janelaJogo;
    private FrameLayout capa;
    private TextView texto;
    private volatile boolean fim;

    private Carregando(Activity act) {
        this.act = act;
        this.prefs = act.getSharedPreferences("karos", Activity.MODE_PRIVATE);
        this.tCriar = System.currentTimeMillis();
        this.tClique = act.getIntent().getLongExtra("karos_t_clique", tCriar);
        this.tAbrir = act.getIntent().getLongExtra("karos_t_abrir", tCriar);
    }

    /** Chamado pelo XServerDisplayActivity (onCreate, depois do setupUI). */
    public static void mostrar(Activity act, XServer xServer, int raizId) {
        if (!act.getIntent().getBooleanExtra("karos_jogo", false)) return;
        Carregando c = new Carregando(act);
        atual = c;
        c.montar(raizId);
        xServer.windowManager.addOnWindowModificationListener(new WindowManager.OnWindowModificationListener() {
            @Override
            public void onMapWindow(Window w) {
                try { c.janela(w); } catch (Throwable ignorado) { }
            }

            @Override
            public void onUpdateWindowContent(Window w) {
                try { if (w == c.janelaJogo) c.quadro(); } catch (Throwable ignorado) { }
            }
        });
        c.relogio();
    }

    /** Chamado no setupXEnvironment, logo antes de ligar o Wine. */
    public static void wine() {
        Carregando c = atual;
        if (c != null && c.tWine == 0) {
            c.tWine = System.currentTimeMillis();
            c.guardar();
        }
    }

    private void montar(int raizId) {
        View raiz = act.findViewById(raizId);
        ViewGroup pai = raiz instanceof ViewGroup ? (ViewGroup) raiz : (ViewGroup) act.getWindow().getDecorView();
        capa = new FrameLayout(act);
        capa.setBackgroundColor(Color.BLACK);
        capa.setClickable(true);
        ImageView fundo = new ImageView(act);
        fundo.setImageResource(com.winlator.R.drawable.fundo_login);
        fundo.setScaleType(ImageView.ScaleType.CENTER_CROP);
        capa.addView(fundo, new FrameLayout.LayoutParams(-1, -1));

        LinearLayout caixa = new LinearLayout(act);
        caixa.setOrientation(LinearLayout.VERTICAL);
        caixa.setGravity(Gravity.CENTER_HORIZONTAL);
        caixa.setPadding(dp(24), dp(14), dp(24), dp(14));
        caixa.setBackgroundColor(0xAA000000);
        ProgressBar roda = new ProgressBar(act);
        caixa.addView(roda, new LinearLayout.LayoutParams(dp(40), dp(40)));
        texto = new TextView(act);
        texto.setTextColor(Color.WHITE);
        texto.setTextSize(16);
        texto.setGravity(Gravity.CENTER);
        texto.setPadding(0, dp(8), 0, 0);
        texto.setText("Carregando o jogo...");
        caixa.addView(texto);
        FrameLayout.LayoutParams lp = new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        lp.bottomMargin = dp(40);
        capa.addView(caixa, lp);
        pai.addView(capa, new ViewGroup.LayoutParams(-1, -1));
    }

    private int dp(int v) {
        return Math.round(v * act.getResources().getDisplayMetrics().density);
    }

    private void janela(Window w) {
        if (fim) return;
        String classe = w.getClassName();
        if (tJanela == 0 && classe != null && !classe.isEmpty()) {
            tJanela = System.currentTimeMillis();
            guardar();
        }
        if (janelaJogo == null && classe != null && classe.toLowerCase(Locale.ROOT).contains("amo")
                && w.getWidth() >= 320 && w.getHeight() >= 240) {
            tJogo = System.currentTimeMillis();
            janelaJogo = w;
            guardar();
        }
    }

    private void quadro() {
        if (fim || tQuadro != 0) return;
        tQuadro = System.currentTimeMillis();
        // um instante para o jogo desenhar a propria tela de carregamento, depois some
        act.runOnUiThread(() -> texto.postDelayed(this::fechar, 1500));
    }

    private void relogio() {
        if (fim) return;
        long agora = System.currentTimeMillis();
        long s = (agora - tCriar) / 1000;
        String etapa;
        if (tWine == 0) etapa = "Preparando a tela";
        else if (tJanela == 0) etapa = "Ligando o Windows";
        else if (tJogo == 0) etapa = "Abrindo o Karos";
        else etapa = "Carregando o jogo";
        texto.setText(etapa + "... " + s + " s\nNa primeira vez demora mais.");
        if (agora - tCriar > LIMITE_MS) {
            fechar();
            return;
        }
        texto.postDelayed(this::relogio, 1000);
    }

    private void fechar() {
        if (fim) return;
        fim = true;
        if (capa != null && capa.getParent() instanceof ViewGroup) ((ViewGroup) capa.getParent()).removeView(capa);
        guardar();
        if (atual == this) atual = null;
    }

    private static String seg(long a, long b) {
        return (a == 0 || b == 0 || b < a) ? "?" : String.format(Locale.ROOT, "%.1f", (b - a) / 1000.0);
    }

    private synchronized void guardar() {
        long fimT = tQuadro != 0 ? tQuadro : System.currentTimeMillis();
        String t = "app " + seg(tClique, tAbrir) + "s | tela " + seg(tCriar, tWine) + "s | windows " + seg(tWine, tJanela)
            + "s | jogo " + seg(tJanela, tJogo) + "s | carga " + seg(tJogo, tQuadro) + "s | total " + seg(tClique, fimT) + "s";
        if (tQuadro == 0) t += fim ? " (janela do jogo nao reconhecida)" : " (jogo fechado antes de terminar)";
        prefs.edit().putString("tempos", t).commit();
    }
}
