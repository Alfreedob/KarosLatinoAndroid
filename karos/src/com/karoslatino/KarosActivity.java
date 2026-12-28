package com.karoslatino;

import android.Manifest;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Bundle;
import android.text.InputType;
import android.widget.ArrayAdapter;
import android.widget.LinearLayout;
import android.widget.Spinner;
import androidx.appcompat.app.AlertDialog;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import android.view.KeyEvent;
import android.view.View;
import android.view.WindowManager;
import android.view.inputmethod.EditorInfo;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.ProgressBar;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import com.winlator.MainActivity;
import com.winlator.R;
import com.winlator.XServerDisplayActivity;
import com.winlator.container.Container;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Tela do Karos Latino: prepara tudo na 1a vez (sistema, container, jogo), confere atualizacao,
 * pede login e senha e abre o jogo. O jogador nunca ve a tela do Winlator.
 */
public class KarosActivity extends AppCompatActivity implements Instalador.Progresso {
    private static final int PEDIDO_ARMAZENAMENTO = 41;

    private TextView tStatus;
    private ProgressBar pBarra;
    private EditText eLogin, eSenha;
    private CheckBox cLembrar, cLeves;
    private Button bJogar;
    private View painelLogin;
    private Spinner sIdioma;
    private final List<String> codigosIdioma = new ArrayList<>();

    private final ExecutorService fila = Executors.newSingleThreadExecutor();
    private Instalador instalador;
    private SharedPreferences prefs;
    private long tClique;
    private boolean ocupado = false;
    private boolean pronto = false;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        setContentView(R.layout.karos_activity);

        tStatus = findViewById(R.id.KStatus);
        pBarra = findViewById(R.id.KBarra);
        eLogin = findViewById(R.id.KLogin);
        eSenha = findViewById(R.id.KSenha);
        cLembrar = findViewById(R.id.KLembrar);
        cLeves = findViewById(R.id.KLeves);
        bJogar = findViewById(R.id.KJogar);
        painelLogin = findViewById(R.id.KPainelLogin);
        sIdioma = findViewById(R.id.KIdioma);
        prefs = getSharedPreferences("karos", MODE_PRIVATE);
        instalador = new Instalador(this, this);

        eLogin.setText(prefs.getString("login", ""));
        cLembrar.setChecked(prefs.getBoolean("lembrar", false));
        cLeves.setChecked(prefs.getBoolean("preencher", true));
        cLeves.setText("Preencher a tela toda (" + Instalador.tamanhoTela(this, true) + ")");
        if (cLembrar.isChecked()) {
            String s = Cofre.abrir(this, prefs.getString("senha", ""));
            if (s != null) eSenha.setText(s);
        }

        bJogar.setOnClickListener(v -> jogar());
        bJogar.setOnLongClickListener(v -> {
            restaurarConfiguracoes();
            return true;
        });
        findViewById(R.id.KSite).setOnClickListener(v -> abrirSite());
        findViewById(R.id.KCriarConta).setOnClickListener(v -> criarConta());
        montarIdiomas();
        eSenha.setOnEditorActionListener((v, actionId, event) -> {
            boolean enter = event != null && event.getKeyCode() == KeyEvent.KEYCODE_ENTER && event.getAction() == KeyEvent.ACTION_DOWN;
            if (actionId == EditorInfo.IME_ACTION_GO || actionId == EditorInfo.IME_ACTION_DONE || enter) {
                jogar();
                return true;
            }
            return false;
        });
        // Toque longo no "engrenagem": abre o Winlator por dentro (so para testes de configuracao).
        findViewById(R.id.KAvancado).setOnLongClickListener(v -> {
            startActivity(new Intent(this, MainActivity.class));
            return true;
        });

        mostrarLogin(false);
        verificarApp();
        if (pedirPermissao()) return;
        preparar();
    }

    private boolean pedirPermissao() {
        if (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.READ_EXTERNAL_STORAGE) == PackageManager.PERMISSION_GRANTED) return false;
        ActivityCompat.requestPermissions(this, new String[]{Manifest.permission.WRITE_EXTERNAL_STORAGE, Manifest.permission.READ_EXTERNAL_STORAGE}, PEDIDO_ARMAZENAMENTO);
        return true;
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, @NonNull String[] permissions, @NonNull int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == PEDIDO_ARMAZENAMENTO) preparar();     // sem a permissao o jogo ainda roda (so perde o D:)
    }

    /** 1a vez: sistema + container + download do jogo. Depois: so confere se esta tudo la. */
    private void preparar() {
        if (ocupado) return;
        ocupado = true;
        mostrarLogin(false);
        fila.execute(() -> {
            String erro = instalador.prepararTudo();
            runOnUiThread(() -> {
                ocupado = false;
                if (erro != null) {
                    etapa(erro, -2);
                    bJogar.setText("TENTAR DE NOVO");
                    bJogar.setEnabled(true);
                    painelLogin.setVisibility(View.VISIBLE);
                    pronto = false;
                    return;
                }
                pronto = true;
                montarIdiomas();
                bJogar.setText("JOGAR");
                etapa(textoPronto(), -2);
                mostrarLogin(true);
            });
        });
    }

    private void jogar() {
        if (ocupado) return;
        if (!pronto) {
            preparar();
            return;
        }
        final String login = eLogin.getText().toString().trim();
        final String senha = eSenha.getText().toString();
        if (login.isEmpty() || senha.isEmpty()) {
            etapa("Digite o login e a senha.", -2);
            return;
        }
        SharedPreferences.Editor ed = prefs.edit().putString("login", login).putBoolean("lembrar", cLembrar.isChecked());
        if (cLembrar.isChecked()) {
            String fechada = Cofre.fechar(this, senha);
            ed.putString("senha", fechada != null ? fechada : "");
        }
        else ed.remove("senha");
        ed.apply();

        final String idioma = idiomaEscolhido();
        final boolean leves = cLeves.isChecked();
        prefs.edit().putString("idioma", idioma).putBoolean("preencher", leves).apply();
        ocupado = true;
        bJogar.setEnabled(false);
        tClique = System.currentTimeMillis();
        fila.execute(() -> {
            // Atualiza ANTES de autorizar: o servidor so guarda a autorizacao por pouco tempo.
            String erro = instalador.atualizarJogo(idioma, leves);
            if (erro == null) erro = instalador.autorizar(login, senha);
            final String fim = erro;
            runOnUiThread(() -> {
                ocupado = false;
                bJogar.setEnabled(true);
                if (fim != null) {
                    etapa(fim, -2);
                    return;
                }
                etapa("Abrindo o jogo...", -1);
                abrirJogo();
            });
        });
    }

    private void abrirJogo() {
        Container c = instalador.getContainer();
        if (c == null) {
            etapa("Instalacao incompleta. Toque em JOGAR de novo.", -2);
            pronto = false;
            return;
        }
        Intent intent = new Intent(this, XServerDisplayActivity.class);
        intent.putExtra("container_id", c.id);
        intent.putExtra("exec_path", instalador.getPastaJogo().getPath() + "/AMo.exe " + instalador.argumentosJogo());
        intent.putExtra("karos_jogo", true);                       // tela de carregamento (Carregando) e controles
        intent.putExtra("karos_pasta", instalador.getPastaJogo().getPath());
        intent.putExtra("karos_render_sujo", prefs.getInt("video_modo", 0) == 9);   // modo J
        intent.putExtra("karos_t_clique", tClique);
        intent.putExtra("karos_t_abrir", System.currentTimeMillis());
        startActivity(intent);
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (pronto && !ocupado) {
            etapa(textoPronto(), -2);
        }
    }

    // ------------------------------------------------------------------ idioma

    /** Lista os idiomas (so os que o jogo instalado tem, depois da 1a instalacao). */
    private void montarIdiomas() {
        Atualizador a = pronto ? instalador.atualizador() : null;
        codigosIdioma.clear();
        List<String> nomes = new ArrayList<>();
        for (String[] l : Atualizador.IDIOMAS) {
            if (a != null && !a.temIdioma(l[0])) continue;
            codigosIdioma.add(l[0]);
            nomes.add(l[1]);
        }
        ArrayAdapter<String> ad = new ArrayAdapter<>(this, R.layout.karos_item_idioma, nomes);
        ad.setDropDownViewResource(R.layout.karos_item_idioma);
        sIdioma.setAdapter(ad);
        String quer = prefs.getString("idioma", null);
        if (quer == null && a != null) quer = a.idiomaAtual();
        if (quer == null) quer = Locale.getDefault().getLanguage();
        int i = codigosIdioma.indexOf(quer);
        sIdioma.setSelection(i >= 0 ? i : Math.max(0, codigosIdioma.indexOf("pt")));
    }

    private String idiomaEscolhido() {
        int i = sIdioma.getSelectedItemPosition();
        return i >= 0 && i < codigosIdioma.size() ? codigosIdioma.get(i) : null;
    }

    /** Toque longo em JOGAR: zera a configuracao do jogo (graficos, tela, som) para o padrao. */
    /** Toque longo em JOGAR: modo de video (testes) ou restaurar configuracoes. */
    private void restaurarConfiguracoes() {
        if (!pronto || ocupado) return;
        int atual = prefs.getInt("video_modo", 0);
        String[] itens = new String[Instalador.MODOS.length + 1];
        for (int i = 0; i < Instalador.MODOS.length; i++) itens[i] = (i == atual ? "> " : "   ") + Instalador.MODOS[i];
        itens[itens.length - 1] = "Restaurar configuracoes do jogo";
        new AlertDialog.Builder(this)
            .setTitle("Modo de video (atual: " + Instalador.MODOS[atual].substring(0, 1) + ")")
            .setItems(itens, (d, w) -> {
                if (w < Instalador.MODOS.length) {
                    prefs.edit().putInt("video_modo", w).apply();
                    etapa("Modo de video " + Instalador.MODOS[w] + ". Toque em JOGAR.", -2);
                } else restaurarDeVez();
            })
            .show();
    }

    private void restaurarDeVez() {
        new AlertDialog.Builder(this)
            .setTitle("Restaurar configuracoes")
            .setMessage("Voltar as configuracoes do jogo (graficos, tela e som) para o padrao? Use se o jogo nao abrir ou ficar com defeito na imagem.")
            .setPositiveButton("RESTAURAR", (d, w) -> fila.execute(() -> {
                try {
                    instalador.limparRegistro();
                    etapa("Configuracoes restauradas. Toque em JOGAR.", -2);
                }
                catch (Exception e) {
                    etapa("Nao consegui restaurar: " + e.getMessage(), -2);
                }
            }))
            .setNegativeButton("Cancelar", null)
            .show();
    }

    // ------------------------------------------------------------------ atualizacao do app

    private void verificarApp() {
        AtualizaApp.arquivo(this).delete();          // sobra de uma atualizacao ja instalada
        new Thread(() -> {
            AtualizaApp.Versao v = AtualizaApp.verificar(this);
            if (v != null) runOnUiThread(() -> oferecerApp(v));
        }).start();
    }

    private void oferecerApp(AtualizaApp.Versao v) {
        if (isFinishing()) return;
        String mb = v.tamanho > 0 ? String.format(Locale.US, " (%d MB)", v.tamanho >> 20) : "";
        new AlertDialog.Builder(this)
            .setTitle("Nova versao do app")
            .setMessage("Esta disponivel a versao " + v.nome + mb + " do KarosLatino (voce tem a " +
                AtualizaApp.versaoInstalada(this) + ").\n\nO jogo ja baixado e o seu login continuam no celular.")
            .setPositiveButton("ATUALIZAR", (d, w) -> baixarApp(v))
            .setNegativeButton("Depois", null)
            .show();
    }

    private void baixarApp(AtualizaApp.Versao v) {
        final java.io.File apk = AtualizaApp.arquivo(this);
        apk.delete();
        etapa("Baixando a versao " + v.nome + "...", 0);
        new Thread(() -> {
            try {
                Rede.baixarArquivo(v.url, apk, v.tamanho, (feito, total) ->
                    etapa(String.format(Locale.US, "Baixando a versao %s (%d / %d MB)", v.nome, feito >> 20, Math.max(total, 0) >> 20),
                        total > 0 ? (int)(feito * 100 / total) : -1));
                runOnUiThread(() -> {
                    etapa("Toque em ATUALIZAR na janela do Android.", -2);
                    try {
                        AtualizaApp.instalar(this, apk);
                    }
                    catch (Exception e) {
                        etapa("Nao consegui abrir o instalador: " + e.getMessage(), -2);
                    }
                });
            }
            catch (Exception e) {
                etapa("Falha ao baixar a nova versao (" + e.getMessage() + ").", -2);
            }
        }).start();
    }

    // ------------------------------------------------------------------ site e cadastro

    private void abrirSite() {
        try {
            startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse("https://www.karoslatino.com.br")));
        }
        catch (Exception e) {
            etapa("Nao encontrei um navegador no celular.", -2);
        }
    }

    private EditText campo(String dica, int tipo) {
        EditText e = new EditText(this);
        e.setHint(dica);
        e.setInputType(tipo);
        e.setSingleLine(true);
        return e;
    }

    private void criarConta() {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        int pad = (int)(20 * getResources().getDisplayMetrics().density);
        box.setPadding(pad, pad / 2, pad, 0);
        final EditText cLogin = campo("Login (2 a 16 letras ou numeros)", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD);
        final EditText cSenha = campo("Senha", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        final EditText cConf = campo("Confirmar senha", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        final EditText cEmail = campo("E-mail (para recuperar a senha)", InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS);
        final TextView aviso = new TextView(this);
        aviso.setTextColor(0xFFFF6B6B);
        box.addView(cLogin);
        box.addView(cSenha);
        box.addView(cConf);
        box.addView(cEmail);
        box.addView(aviso);

        final AlertDialog dlg = new AlertDialog.Builder(this)
            .setTitle("Criar conta")
            .setView(box)
            .setPositiveButton("CRIAR", null)
            .setNegativeButton("Cancelar", null)
            .create();
        dlg.setOnShowListener(d -> dlg.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            final String login = cLogin.getText().toString().trim();
            final String senha = cSenha.getText().toString();
            final String email = cEmail.getText().toString().trim();
            String nucleo = login.replace("_", "");
            if (login.length() < 2 || login.length() > 16 || nucleo.isEmpty() || !nucleo.matches("[\\p{L}\\p{N}]+")) {
                aviso.setText("Login: 2 a 16 letras, numeros ou _.");
                return;
            }
            if (senha.length() < 2) { aviso.setText("Senha muito curta."); return; }
            if (!senha.equals(cConf.getText().toString())) { aviso.setText("As senhas nao conferem."); return; }
            if (!email.isEmpty() && (!email.contains("@") || !email.substring(email.indexOf('@')).contains("."))) {
                aviso.setText("E-mail invalido.");
                return;
            }
            aviso.setTextColor(0xFFF0E6D2);
            aviso.setText("Criando a conta...");
            v.setEnabled(false);
            new Thread(() -> {
                String erro = Instalador.cadastrar(login, senha, email);
                runOnUiThread(() -> {
                    v.setEnabled(true);
                    if (erro != null) {
                        aviso.setTextColor(0xFFFF6B6B);
                        aviso.setText(erro);
                        return;
                    }
                    dlg.dismiss();
                    eLogin.setText(login);
                    eSenha.setText(senha);
                    etapa("Conta criada! Toque em JOGAR.", -2);
                });
            }).start();
        }));
        dlg.show();
    }

    private void mostrarLogin(boolean sim) {
        sIdioma.setEnabled(sim);
        eLogin.setEnabled(sim);
        eSenha.setEnabled(sim);
        cLembrar.setEnabled(sim);
        cLeves.setEnabled(sim);
        bJogar.setEnabled(sim);
        painelLogin.setVisibility(View.VISIBLE);
    }

    /** "Pronto para jogar." + o tempo da ultima abertura do jogo (Carregando). */
    private String textoPronto() {
        String t = prefs.getString("tempos", "");
        if (t.isEmpty()) return "Pronto para jogar.";
        // curto, para caber no cartao: so total, carga e o detalhe da carga
        String curto = t;
        int a = t.indexOf("carga "), b = t.indexOf("total ");
        if (a >= 0 && b >= 0) {
            int fa = t.indexOf('|', a), fb = t.indexOf(' ', b + 6);
            String carga = t.substring(a, fa > a ? fa : t.length()).trim();
            String total = t.substring(b, fb > b ? fb : t.length()).trim();
            int n = t.indexOf('\n');
            curto = total + " | " + carga + (n >= 0 ? t.substring(n) : "");
        }
        return "Pronto para jogar.\nUltima abertura: " + curto;
    }

    /** pct: 0..100 = barra; -1 = barra girando; -2 = sem barra. Pode ser chamado de qualquer thread. */
    @Override
    public void etapa(final String texto, final int pct) {
        runOnUiThread(() -> {
            tStatus.setText(texto);
            if (pct == -2) pBarra.setVisibility(View.INVISIBLE);
            else {
                pBarra.setVisibility(View.VISIBLE);
                pBarra.setIndeterminate(pct < 0);
                if (pct >= 0) pBarra.setProgress(pct);
            }
        });
    }
}
