package com.karoslatino;

import android.Manifest;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.os.Bundle;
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
    private CheckBox cLembrar;
    private Button bJogar;
    private View painelLogin;

    private final ExecutorService fila = Executors.newSingleThreadExecutor();
    private Instalador instalador;
    private SharedPreferences prefs;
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
        bJogar = findViewById(R.id.KJogar);
        painelLogin = findViewById(R.id.KPainelLogin);
        prefs = getSharedPreferences("karos", MODE_PRIVATE);
        instalador = new Instalador(this, this);

        eLogin.setText(prefs.getString("login", ""));
        cLembrar.setChecked(prefs.getBoolean("lembrar", false));
        if (cLembrar.isChecked()) {
            String s = Cofre.abrir(this, prefs.getString("senha", ""));
            if (s != null) eSenha.setText(s);
        }

        bJogar.setOnClickListener(v -> jogar());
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
                bJogar.setText("JOGAR");
                etapa("Pronto para jogar.", -2);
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

        ocupado = true;
        bJogar.setEnabled(false);
        fila.execute(() -> {
            // Atualiza ANTES de autorizar: o servidor so guarda a autorizacao por pouco tempo.
            String erro = instalador.atualizarJogo();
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
        intent.putExtra("exec_path", instalador.getPastaJogo().getPath() + "/AMo.exe alpha Test");
        startActivity(intent);
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (pronto && !ocupado) etapa("Pronto para jogar.", -2);
    }

    private void mostrarLogin(boolean sim) {
        eLogin.setEnabled(sim);
        eSenha.setEnabled(sim);
        cLembrar.setEnabled(sim);
        bJogar.setEnabled(sim);
        painelLogin.setVisibility(View.VISIBLE);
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
