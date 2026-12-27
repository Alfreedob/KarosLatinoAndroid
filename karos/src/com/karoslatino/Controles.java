package com.karoslatino;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.text.InputType;
import android.util.SparseArray;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;

import com.winlator.renderer.ViewTransformation;
import com.winlator.xserver.Keyboard;
import com.winlator.xserver.Pointer;
import com.winlator.xserver.XKeycode;
import com.winlator.xserver.XServer;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/**
 * Controles de toque do Karos, por cima do jogo (so quando o app do Karos abre o jogo):
 * - toque direto: tocar = clique esquerdo no ponto; arrastar = arrastar com o botao esquerdo (magias/pocoes para a
 *   barra, itens); segurar parado 0,5 s = clique direito; dois dedos = girar a camera (botao direito arrastado) e
 *   pinca = zoom (rodinha);
 * - joystick = W A S D; botoes = teclas do jogo (barra 1..= e, com ALT ligado, Alt+1..Alt+=);
 * - CHAT abre o teclado do celular e digita no chat do jogo; ≡ abre o menu do Winlator; o olho esconde os botoes.
 * Layout: gmxp-cfg/controles.json na pasta do jogo (vai pela atualizacao); sem ele, o padrao abaixo.
 * Cada botao: ax, ay = canto/ponto da tela em fracao (0..1); dx, dy = deslocamento em dp; r = raio em dp;
 * teclas = nomes do XKeycode sem "KEY_" separados por + (ex.: "ALT_L+1") ou CHAT / MENU / OCULTAR / ALT;
 * barra = true -> com ALT ligado manda Alt+tecla.
 */
public final class Controles extends View {
    private static final String PADRAO = "{\"joystick\":{\"ax\":0,\"ay\":1,\"dx\":115,\"dy\":-110,\"r\":70},\"botoes\":["
        + "{\"rotulo\":\"ALVO\",\"teclas\":\"TAB\",\"ax\":1,\"ay\":1,\"dx\":-80,\"dy\":-80,\"r\":44},"
        + arco(new String[]{"1", "2", "3", "4", "5"}, 110, 24)
        + arco(new String[]{"6", "7", "8", "9", "0", "MINUS", "EQUAL"}, 175, 24)
        + "{\"rotulo\":\"PEGAR\",\"teclas\":\"F\",\"ax\":0,\"ay\":1,\"dx\":235,\"dy\":-40,\"r\":24},"
        + "{\"rotulo\":\"PULAR\",\"teclas\":\"SPACE\",\"ax\":1,\"ay\":1,\"dx\":-26,\"dy\":-26,\"r\":20},"
        + "{\"rotulo\":\"ALT\",\"teclas\":\"ALT\",\"ax\":1,\"ay\":1,\"dx\":-24,\"dy\":-150,\"r\":20},"
        + "{\"rotulo\":\"AUTO\",\"teclas\":\"BRACKET_LEFT\",\"ax\":1,\"ay\":1,\"dx\":-150,\"dy\":-300,\"r\":26},"
        + "{\"rotulo\":\"PK\",\"teclas\":\"X\",\"ax\":1,\"ay\":1,\"dx\":-84,\"dy\":-300,\"r\":26},"
        + "{\"rotulo\":\"MOCH\",\"teclas\":\"B\",\"ax\":0.5,\"ay\":0,\"dx\":-210,\"dy\":28,\"r\":22},"
        + "{\"rotulo\":\"PERS\",\"teclas\":\"C\",\"ax\":0.5,\"ay\":0,\"dx\":-150,\"dy\":28,\"r\":22},"
        + "{\"rotulo\":\"HAB\",\"teclas\":\"K\",\"ax\":0.5,\"ay\":0,\"dx\":-90,\"dy\":28,\"r\":22},"
        + "{\"rotulo\":\"MISS\",\"teclas\":\"L\",\"ax\":0.5,\"ay\":0,\"dx\":-30,\"dy\":28,\"r\":22},"
        + "{\"rotulo\":\"ESC\",\"teclas\":\"ESC\",\"ax\":0.5,\"ay\":0,\"dx\":30,\"dy\":28,\"r\":22},"
        + "{\"rotulo\":\"CHAT\",\"teclas\":\"CHAT\",\"ax\":0.5,\"ay\":0,\"dx\":90,\"dy\":28,\"r\":22},"
        + "{\"rotulo\":\"≡\",\"teclas\":\"MENU\",\"ax\":0.5,\"ay\":0,\"dx\":150,\"dy\":28,\"r\":22},"
        + "{\"rotulo\":\"OCULTAR\",\"teclas\":\"OCULTAR\",\"ax\":0.5,\"ay\":0,\"dx\":210,\"dy\":28,\"r\":22}"
        + "]}";

    /** botoes da barra em arco em volta do botao ALVO (de 170 a 280 graus). */
    private static String arco(String[] teclas, int dist, int r) {
        StringBuilder sb = new StringBuilder();
        for (int i = 0; i < teclas.length; i++) {
            double ang = Math.toRadians(170 + 110.0 * i / (teclas.length - 1));
            int dx = -80 + (int) Math.round(Math.cos(ang) * dist), dy = -80 + (int) Math.round(Math.sin(ang) * dist);
            String rot = teclas[i].equals("MINUS") ? "-" : teclas[i].equals("EQUAL") ? "=" : teclas[i];
            sb.append("{\"rotulo\":\"").append(rot).append("\",\"teclas\":\"").append(teclas[i])
                .append("\",\"barra\":true,\"ax\":1,\"ay\":1,\"dx\":").append(dx).append(",\"dy\":").append(dy)
                .append(",\"r\":").append(r).append("},");
        }
        return sb.toString();
    }

    private static final class Botao {
        String rotulo, teclas;
        boolean barra;
        float ax, ay, dx, dy, r;
        float cx, cy, raio;          // em pixels, calculado no onSizeChanged
        boolean apertado;
        XKeycode[] codigos;
    }

    private final Activity act;
    private final XServer xs;
    private final float dens;
    private final List<Botao> botoes = new ArrayList<>();
    private final Botao joy = new Botao();
    private final Paint pFundo = new Paint(Paint.ANTI_ALIAS_FLAG), pBorda = new Paint(Paint.ANTI_ALIAS_FLAG),
        pTexto = new Paint(Paint.ANTI_ALIAS_FLAG), pAceso = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final ViewTransformation vt = new ViewTransformation();

    private boolean alt, oculto;
    private float joyX, joyY;             // pino do joystick (pixels)
    private int joyDedo = -1;
    private final boolean[] wasd = new boolean[4];   // W A S D
    // dedos: id -> o que o dedo esta fazendo
    private final SparseArray<Object> dedos = new SparseArray<>();
    private static final Object TELA = new Object();

    // toque direto na tela (um dedo)
    private int telaDedo = -1;
    private float tx0, ty0;
    private long t0;
    private boolean arrastando, direitoFeito;
    // dois dedos: camera e zoom
    private boolean camera;
    private float camMx, camMy, camDist;
    private final Runnable segurar = this::cliqueDireito;

    private Controles(Activity act, XServer xs) {
        super(act);
        this.act = act;
        this.xs = xs;
        this.dens = act.getResources().getDisplayMetrics().density;
        pFundo.setColor(0x66000000);
        pAceso.setColor(0x99C8963C);
        pBorda.setStyle(Paint.Style.STROKE);
        pBorda.setStrokeWidth(2 * dens);
        pBorda.setColor(0xCCC8963C);
        pTexto.setColor(Color.WHITE);
        pTexto.setTextAlign(Paint.Align.CENTER);
        pTexto.setFakeBoldText(true);
    }

    /** Chamado pelo XServerDisplayActivity (onCreate, depois do setupUI). */
    public static void mostrar(Activity act, XServer xs, int raizId) {
        if (!act.getIntent().getBooleanExtra("karos_jogo", false)) return;
        Controles c = new Controles(act, xs);
        c.carregar(act.getIntent().getStringExtra("karos_pasta"));
        ViewGroup raiz = act.findViewById(raizId);
        raiz.addView(c, new ViewGroup.LayoutParams(-1, -1));
    }

    private void carregar(String pasta) {
        String json = PADRAO;
        try {
            if (pasta != null) {
                File f = new File(pasta, "gmxp-cfg/controles.json");
                if (f.isFile()) json = new String(java.nio.file.Files.readAllBytes(f.toPath()), StandardCharsets.UTF_8);
            }
            montar(new JSONObject(json));
        } catch (Throwable e) {
            botoes.clear();
            try { montar(new JSONObject(PADRAO)); } catch (Throwable ignorado) { }
        }
    }

    private void montar(JSONObject o) throws Exception {
        JSONObject j = o.optJSONObject("joystick");
        if (j != null) ler(joy, j);
        else joy.r = 0;
        JSONArray a = o.getJSONArray("botoes");
        for (int i = 0; i < a.length(); i++) {
            Botao b = new Botao();
            JSONObject x = a.getJSONObject(i);
            ler(b, x);
            b.rotulo = x.optString("rotulo", "?");
            b.teclas = x.optString("teclas", "");
            b.barra = x.optBoolean("barra", false);
            List<XKeycode> cs = new ArrayList<>();
            for (String t : b.teclas.split("\\+")) {
                try { cs.add(XKeycode.valueOf("KEY_" + t.trim().toUpperCase())); } catch (Throwable ignorado) { }
            }
            b.codigos = cs.toArray(new XKeycode[0]);
            botoes.add(b);
        }
    }

    private static void ler(Botao b, JSONObject x) {
        b.ax = (float) x.optDouble("ax", 0);
        b.ay = (float) x.optDouble("ay", 0);
        b.dx = (float) x.optDouble("dx", 0);
        b.dy = (float) x.optDouble("dy", 0);
        b.r = (float) x.optDouble("r", 24);
    }

    @Override
    protected void onSizeChanged(int w, int h, int ow, int oh) {
        posicionar(joy, w, h);
        for (Botao b : botoes) posicionar(b, w, h);
        joyX = joy.cx;
        joyY = joy.cy;
        vt.update(w, h, xs.screenInfo.width, xs.screenInfo.height);
    }

    private void posicionar(Botao b, int w, int h) {
        b.cx = b.ax * w + b.dx * dens;
        b.cy = b.ay * h + b.dy * dens;
        b.raio = b.r * dens;
    }

    // ------------------------------------------------------------------ desenho

    @Override
    protected void onDraw(Canvas c) {
        for (Botao b : botoes) {
            if (oculto && !"OCULTAR".equals(b.teclas)) continue;
            boolean aceso = b.apertado || ("ALT".equals(b.teclas) && alt);
            c.drawCircle(b.cx, b.cy, b.raio, aceso ? pAceso : pFundo);
            c.drawCircle(b.cx, b.cy, b.raio, pBorda);
            String rot = b.barra && alt ? "A" + b.rotulo : "OCULTAR".equals(b.teclas) ? (oculto ? "VER" : "OCULT") : b.rotulo;
            pTexto.setTextSize(Math.min(b.raio * 0.7f, b.raio * 2.6f / Math.max(2, rot.length())));
            c.drawText(rot, b.cx, b.cy - (pTexto.ascent() + pTexto.descent()) / 2, pTexto);
        }
        if (!oculto && joy.r > 0) {
            c.drawCircle(joy.cx, joy.cy, joy.raio, pFundo);
            c.drawCircle(joy.cx, joy.cy, joy.raio, pBorda);
            c.drawCircle(joyX, joyY, joy.raio * 0.42f, joyDedo >= 0 ? pAceso : pFundo);
            c.drawCircle(joyX, joyY, joy.raio * 0.42f, pBorda);
        }
    }

    // ------------------------------------------------------------------ toque

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int acao = e.getActionMasked();
        int idx = e.getActionIndex();
        switch (acao) {
            case MotionEvent.ACTION_DOWN:
            case MotionEvent.ACTION_POINTER_DOWN:
                descer(e.getPointerId(idx), e.getX(idx), e.getY(idx), e);
                break;
            case MotionEvent.ACTION_MOVE:
                for (int i = 0; i < e.getPointerCount(); i++) mover(e.getPointerId(i), e.getX(i), e.getY(i), e);
                break;
            case MotionEvent.ACTION_UP:
            case MotionEvent.ACTION_POINTER_UP:
                subir(e.getPointerId(idx), e.getX(idx), e.getY(idx));
                break;
            case MotionEvent.ACTION_CANCEL:
                for (int i = 0; i < e.getPointerCount(); i++) subir(e.getPointerId(i), e.getX(i), e.getY(i));
                break;
        }
        invalidate();
        return true;
    }

    private Botao achar(float x, float y) {
        for (Botao b : botoes) {
            if (oculto && !"OCULTAR".equals(b.teclas)) continue;
            float dx = x - b.cx, dy = y - b.cy;
            if (dx * dx + dy * dy <= b.raio * b.raio * 1.15f) return b;
        }
        return null;
    }

    private void descer(int id, float x, float y, MotionEvent e) {
        Botao b = achar(x, y);
        if (b != null) {
            dedos.put(id, b);
            apertar(b);
            return;
        }
        if (!oculto && joy.r > 0 && joyDedo < 0 && Math.hypot(x - joy.cx, y - joy.cy) <= joy.raio * 1.2f) {
            joyDedo = id;
            dedos.put(id, joy);
            joystick(x, y);
            return;
        }
        dedos.put(id, TELA);
        if (telaDedo < 0 && !camera) {
            telaDedo = id;
            tx0 = x;
            ty0 = y;
            t0 = System.currentTimeMillis();
            arrastando = direitoFeito = false;
            ponteiro(x, y);
            postDelayed(segurar, 500);
        } else if (!camera && telaDedo >= 0) {
            // segundo dedo na tela: camera (botao direito arrastado) e zoom
            removeCallbacks(segurar);
            if (arrastando) xs.injectPointerButtonRelease(Pointer.Button.BUTTON_LEFT);
            arrastando = false;
            camera = true;
            int i0 = e.findPointerIndex(telaDedo);
            float x0 = i0 >= 0 ? e.getX(i0) : tx0, y0 = i0 >= 0 ? e.getY(i0) : ty0;
            camMx = (x0 + x) / 2;
            camMy = (y0 + y) / 2;
            camDist = (float) Math.hypot(x - x0, y - y0);
            ponteiro(camMx, camMy);
            xs.injectPointerButtonPress(Pointer.Button.BUTTON_RIGHT);
        }
    }

    private void mover(int id, float x, float y, MotionEvent e) {
        Object o = dedos.get(id);
        if (o == joy) {
            joystick(x, y);
        } else if (o == TELA) {
            if (camera) {
                int[] tela = new int[2];
                int n = 0;
                float sx = 0, sy = 0;
                for (int i = 0; i < e.getPointerCount() && n < 2; i++) {
                    if (dedos.get(e.getPointerId(i)) != TELA) continue;
                    sx += e.getX(i);
                    sy += e.getY(i);
                    tela[n++] = i;
                }
                if (n < 2) return;
                float mx = sx / 2, my = sy / 2;
                float dist = (float) Math.hypot(e.getX(tela[0]) - e.getX(tela[1]), e.getY(tela[0]) - e.getY(tela[1]));
                if (id == e.getPointerId(tela[0])) {
                    xs.injectPointerMoveDelta(Math.round((mx - camMx) / vt.aspect), Math.round((my - camMy) / vt.aspect));
                    camMx = mx;
                    camMy = my;
                    float passo = 40 * dens;
                    while (dist - camDist > passo) { roda(Pointer.Button.BUTTON_SCROLL_UP); camDist += passo; }
                    while (camDist - dist > passo) { roda(Pointer.Button.BUTTON_SCROLL_DOWN); camDist -= passo; }
                }
            } else if (id == telaDedo && !direitoFeito) {
                if (!arrastando && Math.hypot(x - tx0, y - ty0) > 12 * dens) {
                    removeCallbacks(segurar);
                    arrastando = true;
                    ponteiro(tx0, ty0);
                    xs.injectPointerButtonPress(Pointer.Button.BUTTON_LEFT);
                }
                if (arrastando) ponteiro(x, y);
            }
        }
    }

    private void subir(int id, float x, float y) {
        Object o = dedos.get(id);
        dedos.remove(id);
        if (o instanceof Botao && o != joy) {
            soltar((Botao) o);
        } else if (o == joy) {
            joyDedo = -1;
            joyX = joy.cx;
            joyY = joy.cy;
            wasd(false, false, false, false);
        } else if (o == TELA) {
            if (camera) {
                boolean resta = false;
                for (int i = 0; i < dedos.size(); i++) if (dedos.valueAt(i) == TELA) resta = true;
                if (!resta || id == telaDedo) {
                    xs.injectPointerButtonRelease(Pointer.Button.BUTTON_RIGHT);
                    camera = false;
                    telaDedo = -1;
                }
                return;
            }
            if (id != telaDedo) return;
            removeCallbacks(segurar);
            telaDedo = -1;
            if (arrastando) {
                ponteiro(x, y);
                xs.injectPointerButtonRelease(Pointer.Button.BUTTON_LEFT);
            } else if (!direitoFeito) {
                ponteiro(tx0, ty0);
                xs.injectPointerButtonPress(Pointer.Button.BUTTON_LEFT);
                postDelayed(() -> xs.injectPointerButtonRelease(Pointer.Button.BUTTON_LEFT), 40);
            }
            arrastando = false;
        }
    }

    private void cliqueDireito() {
        if (telaDedo < 0 || arrastando || camera) return;
        direitoFeito = true;
        ponteiro(tx0, ty0);
        xs.injectPointerButtonPress(Pointer.Button.BUTTON_RIGHT);
        postDelayed(() -> xs.injectPointerButtonRelease(Pointer.Button.BUTTON_RIGHT), 40);
    }

    private void roda(Pointer.Button b) {
        xs.injectPointerButtonPress(b);
        xs.injectPointerButtonRelease(b);
    }

    /** posicao do dedo (tela do celular) -> posicao no jogo. */
    private void ponteiro(float x, float y) {
        int gx = Math.round((x - vt.viewOffsetX) / vt.aspect), gy = Math.round((y - vt.viewOffsetY) / vt.aspect);
        gx = Math.max(0, Math.min(xs.screenInfo.width - 1, gx));
        gy = Math.max(0, Math.min(xs.screenInfo.height - 1, gy));
        xs.injectPointerMove(gx, gy);
    }

    // ------------------------------------------------------------------ joystick

    private void joystick(float x, float y) {
        float dx = x - joy.cx, dy = y - joy.cy;
        float d = (float) Math.hypot(dx, dy), max = joy.raio * 0.75f;
        if (d > max) { dx = dx / d * max; dy = dy / d * max; }
        joyX = joy.cx + dx;
        joyY = joy.cy + dy;
        if (d < joy.raio * 0.25f) { wasd(false, false, false, false); return; }
        double ang = Math.toDegrees(Math.atan2(dy, dx));   // 0 = direita, 90 = baixo
        boolean dir = ang > -67.5 && ang < 67.5, baixo = ang > 22.5 && ang < 157.5,
            esq = ang > 112.5 || ang < -112.5, cima = ang < -22.5 && ang > -157.5;
        wasd(cima, esq, baixo, dir);
    }

    private void wasd(boolean w, boolean a, boolean s, boolean d) {
        boolean[] quer = {w, a, s, d};
        XKeycode[] k = {XKeycode.KEY_W, XKeycode.KEY_A, XKeycode.KEY_S, XKeycode.KEY_D};
        for (int i = 0; i < 4; i++) {
            if (quer[i] == wasd[i]) continue;
            wasd[i] = quer[i];
            if (quer[i]) xs.injectKeyPress(k[i]);
            else xs.injectKeyRelease(k[i]);
        }
    }

    // ------------------------------------------------------------------ botoes

    private void apertar(Botao b) {
        b.apertado = true;
        switch (b.teclas) {
            case "ALT": alt = !alt; return;
            case "OCULTAR": oculto = !oculto; return;
            case "MENU": abrirMenu(); return;
            case "CHAT": chat(); return;
        }
        if (b.barra && alt) xs.injectKeyPress(XKeycode.KEY_ALT_L);
        for (XKeycode k : b.codigos) xs.injectKeyPress(k);
    }

    private void soltar(Botao b) {
        b.apertado = false;
        if (b.codigos == null) return;
        for (int i = b.codigos.length - 1; i >= 0; i--) xs.injectKeyRelease(b.codigos[i]);
        if (b.barra && alt) xs.injectKeyRelease(XKeycode.KEY_ALT_L);
    }

    private void abrirMenu() {
        try {
            androidx.drawerlayout.widget.DrawerLayout dl = act.findViewById(com.winlator.R.id.DrawerLayout);
            dl.openDrawer(androidx.core.view.GravityCompat.START);
        } catch (Throwable ignorado) { }
    }

    private void tecla(XKeycode k) {
        xs.injectKeyPress(k);
        postDelayed(() -> xs.injectKeyRelease(k), 40);
    }

    /** Enter abre o chat do jogo; o texto vem do teclado do celular e e digitado tecla por tecla; Enter envia. */
    private void chat() {
        tecla(XKeycode.KEY_ENTER);
        final EditText campo = new EditText(act);
        campo.setSingleLine(true);
        campo.setInputType(InputType.TYPE_CLASS_TEXT);
        campo.setImeOptions(EditorInfo.IME_ACTION_SEND);
        final AlertDialog d = new AlertDialog.Builder(act)
            .setTitle("Mensagem")
            .setView(campo)
            .setPositiveButton("Enviar", (dd, w) -> digitar(campo.getText().toString(), true))
            .setNegativeButton("Cancelar", (dd, w) -> tecla(XKeycode.KEY_ESC))
            .create();
        campo.setOnEditorActionListener((v, acao, ev) -> {
            if (acao == EditorInfo.IME_ACTION_SEND || acao == EditorInfo.IME_ACTION_DONE) {
                d.dismiss();
                digitar(campo.getText().toString(), true);
                return true;
            }
            return false;
        });
        d.getWindow().setSoftInputMode(android.view.WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_VISIBLE);
        d.getWindow().setGravity(Gravity.TOP);
        d.show();
        campo.requestFocus();
    }

    private void digitar(final String texto, final boolean enviar) {
        new Thread(() -> {
            try {
                Thread.sleep(150);
                for (int i = 0; i < texto.length(); ) {
                    int cp = texto.codePointAt(i);
                    i += Character.charCount(cp);
                    int keysym = cp < 0x100 ? cp : 0x1000000 | cp;
                    XKeycode k = teclaLivre(keysym);
                    xs.injectKeyPress(k, keysym);
                    Thread.sleep(25);
                    xs.injectKeyRelease(k);
                    Thread.sleep(25);
                }
                if (enviar) {
                    xs.injectKeyPress(XKeycode.KEY_ENTER);
                    Thread.sleep(40);
                    xs.injectKeyRelease(XKeycode.KEY_ENTER);
                }
            } catch (Throwable ignorado) { }
        }, "karos-chat").start();
    }

    /** Mesmo jeito do Winlator (Keyboard.getCustomXKeycodeForKeysym) para letras sem tecla fixa. */
    private XKeycode teclaLivre(int keysym) {
        Keyboard kb = xs.keyboard;
        XKeycode[] custom = XKeycode.getCustomKeys();
        for (XKeycode k : custom) if (kb.hasKeysym(k.id, keysym)) return k;
        for (XKeycode k : custom) {
            int i = k.id - Keyboard.MIN_KEYCODE;
            if (kb.keysyms[i * Keyboard.KEYSYMS_PER_KEYCODE] == 0) return k;
        }
        for (XKeycode k : custom) {
            int i = k.id - Keyboard.MIN_KEYCODE;
            kb.keysyms[i * Keyboard.KEYSYMS_PER_KEYCODE] = 0;
            kb.keysyms[i * Keyboard.KEYSYMS_PER_KEYCODE + 1] = 0;
        }
        return XKeycode.KEY_CUSTOM_1;
    }
}
