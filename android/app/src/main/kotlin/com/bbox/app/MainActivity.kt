package com.bbox.app

import android.app.UiModeManager
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "bbox/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTv" -> result.success(isTv())
                    // Sair = ir para o fundo: o Flutter (e a lista carregada) fica vivo.
                    "moveToBack" -> result.success(moveTaskToBack(true))
                    // Vídeo na tela: esconde também a barra de status.
                    "videoFullscreen" -> {
                        videoFullscreen = call.arguments == true
                        hideSystemBars()
                        result.success(null)
                    }
                    // Shows: vídeo/playlist do YouTube no app do YouTube.
                    "openYoutube" -> result.success(openYoutube(call.arguments as String))
                    else -> result.notImplemented()
                }
            }
    }

    private var videoFullscreen = false

    // Esconde os botões de navegação do rodapé (voltar, início, recentes); a
    // barra de status fica, menos com vídeo na tela. Arrastar da borda de baixo mostra os botões por
    // um instante. Reaplica ao voltar o foco (teclado, diálogos, outro app).
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) hideSystemBars()
    }

    private fun hideSystemBars() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.insetsController?.let {
                it.hide(WindowInsets.Type.navigationBars())
                if (videoFullscreen) {
                    it.hide(WindowInsets.Type.statusBars())
                } else {
                    it.show(WindowInsets.Type.statusBars())
                }
                it.systemBarsBehavior =
                    WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            var flags = View.SYSTEM_UI_FLAG_HIDE_NAVIGATION or
                View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY or
                View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            if (videoFullscreen) flags = flags or View.SYSTEM_UI_FLAG_FULLSCREEN
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = flags
        }
    }

    // App do YouTube de TV, senão o de celular, senão quem abrir o link.
    private fun openYoutube(url: String): Boolean {
        val uri = Uri.parse(url)
        val packages = listOf("com.google.android.youtube.tv", "com.google.android.youtube", null)
        for (pkg in packages) {
            val intent = Intent(Intent.ACTION_VIEW, uri)
            if (pkg != null) intent.setPackage(pkg)
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
            }
        }
        return false
    }

    /// Android TV ou TV Box (leanback ou modo TV).
    private fun isTv(): Boolean {
        val ui = getSystemService(Context.UI_MODE_SERVICE) as UiModeManager
        return ui.currentModeType == Configuration.UI_MODE_TYPE_TELEVISION ||
            packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK)
    }
}
