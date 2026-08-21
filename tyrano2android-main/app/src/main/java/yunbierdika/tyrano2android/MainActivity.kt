package yunbierdika.tyrano2android

import android.annotation.SuppressLint
import android.app.AlertDialog
import android.app.ProgressDialog
import android.content.DialogInterface
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController
import android.view.WindowManager
import android.webkit.ConsoleMessage
import android.webkit.JavascriptInterface
import android.webkit.MimeTypeMap
import android.webkit.WebChromeClient
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebSettings
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.result.contract.ActivityResultContracts
import androidx.documentfile.provider.DocumentFile
import androidx.webkit.WebViewAssetLoader
import yunbierdika.tyrano2android.utils.JavaScriptInterface
import yunbierdika.tyrano2android.utils.WriteLogToLocal
import androidx.core.net.toUri
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.io.IOException

class MainActivity : ComponentActivity() {

    // WebView实例
    private lateinit var gameWebView: WebView

    // 日志输出实例
    private lateinit var writeLogToLocal: WriteLogToLocal

    // 游戏数据目录：Android/data/game.devilconnection/files/game/
    private lateinit var gameDir: File

    // 页面是否加载完成（完成前不调用 _tyrano_player 接口）
    @Volatile
    private var pageLoaded: Boolean = false

    // 选择游戏数据文件夹（SAF）
    private val pickGameFolder =
        registerForActivityResult(ActivityResultContracts.OpenDocumentTree()) { uri ->
            if (uri != null) {
                try {
                    contentResolver.takePersistableUriPermission(
                        uri,
                        Intent.FLAG_GRANT_READ_URI_PERMISSION
                    )
                } catch (e: Exception) {
                    // 忽略持久化权限失败
                }
                importGameDataFromTree(uri)
            }
        }

    @SuppressLint("SetJavaScriptEnabled")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        // 动态设置屏幕方向为横屏
        requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE

        // 保持屏幕常亮
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)

        // 初始化日志输出实例
        writeLogToLocal = WriteLogToLocal(this)

        // 游戏数据目录
        gameDir = File(getExternalFilesDir(null), "game")

        // 初始化 WebView
        gameWebView = setupGameWebView()
        setContentView(gameWebView)

        // 仅在savedInstanceState为空时加载初始URL
        if (savedInstanceState == null) {
            // 游戏数据存在则加载游戏，否则显示帮助页
            if (File(gameDir, "index.html").isFile) {
                gameWebView.loadUrl("https://appassets.androidplatform.net/game/index.html")
            } else {
                gameWebView.loadUrl("https://appassets.androidplatform.net/assets/help.html")
            }
        } else {
            gameWebView.restoreState(savedInstanceState)
        }

        // 创建 OnBackPressedCallback，拦截返回键误操作
        val callback: OnBackPressedCallback = object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                // 弹出确认框
                AlertDialog.Builder(this@MainActivity)
                    .setTitle(R.string.back_pressed_title)
                    .setMessage(R.string.back_pressed_message)
                    .setPositiveButton(R.string.back_pressed_positive) { _: DialogInterface?, _: Int -> finish() }
                    .setNegativeButton(R.string.back_pressed_negative, null)
                    .show()
            }
        }

        // 将 callback 添加到 OnBackPressedDispatcher
        onBackPressedDispatcher.addCallback(this, callback)
    }

    // 启动游戏方法
    @SuppressLint("SetJavaScriptEnabled")
    private fun setupGameWebView(): WebView {
        val webView = WebView(this)

        // 配置WebView设置
        webView.settings.apply {
            // 启用WebView中的JavaScript支持
            javaScriptEnabled = true
            // 启用DOM存储支持
            domStorageEnabled = true
            // 允许媒体内容在没有用户手势的情况下自动播放
            mediaPlaybackRequiresUserGesture = false

            // 允许WebView适应屏幕宽度（启用视口支持）
            useWideViewPort = true
            loadWithOverviewMode = true

            // 允许WebView访问本地文件
            allowFileAccess = true
            allowContentAccess = true

            // 设置缓存模式（LOAD_DEFAULT：拦截器接管所有请求，避免缓存模式与拦截交互导致首请求失败）
            cacheMode = WebSettings.LOAD_DEFAULT

            // 图片自动加载
            loadsImagesAutomatically = true

            // 多窗口支持
            setSupportMultipleWindows(true)
            javaScriptCanOpenWindowsAutomatically = true

            // 禁止系统自动缩放字体，避免文字抽搐、变大
            textZoom = 100

            // 优化缩放体验
            builtInZoomControls = false
            displayZoomControls = false

            // 防止某些设备缩放导致页面抖动
            setSupportZoom(false)
        }

        // 背景色
        webView.setBackgroundColor(Color.BLACK)

        // 加速策略改为默认
        webView.setLayerType(View.LAYER_TYPE_NONE, null)

        // 添加JavaScript接口
        webView.addJavascriptInterface(
            JavaScriptInterface(this, writeLogToLocal),
            "appJsInterface"
        )
        // 添加游戏数据导入接口
        webView.addJavascriptInterface(
            GameDataImportHelper(),
            "androidHelper"
        )

        // 使用 WebViewAssetLoader 加载游戏数据：
        //  /game/   -> Android/data/包名/files/game/（外部游戏数据，手动处理以支持 Range）
        //  /assets/ -> APK 内 assets（帮助页等）
        val assetLoader = WebViewAssetLoader.Builder()
            .addPathHandler("/assets/", WebViewAssetLoader.AssetsPathHandler(this))
            .build()

        webView.webViewClient = object : WebViewClient() {
            override fun shouldInterceptRequest(view: WebView?, request: WebResourceRequest): WebResourceResponse? {
                var urlStr = request.url.toString()

                // 忽略 favicon.ico 请求
                if (urlStr.endsWith("favicon.ico")) {
                    // 返回一个空的 200 响应（避免出现错误日志）
                    return WebResourceResponse("image/x-icon", null,
                        ByteArrayInputStream(ByteArray(0))
                    )
                }

                // 修正路径中的重复斜杠
                urlStr = urlStr.replace(Regex("/{2,}"), "/").replace("https:/", "https://")

                // 记录资源请求日志
                //writeLogToLocal.logDebug("Request: $urlStr")

                // 创建新的 Uri
                val fixedUri = urlStr.toUri()

                // /game/ 下的文件直接从外部目录读取（支持 HTTP Range，视频/音频播放必需）
                if (fixedUri.host == "appassets.androidplatform.net" &&
                    fixedUri.path?.startsWith("/game/") == true
                ) {
                    val relPath = fixedUri.path!!.removePrefix("/game/")
                    val file = File(gameDir, relPath)
                    if (!file.isFile) {
                        writeLogToLocal.logError("Not found in game dir: $relPath")
                        return null
                    }
                    return serveFile(file, request)
                }

                // 非 /game/ 的 appassets 请求（可能造成破损图标）：记录以便排查
                if (fixedUri.host == "appassets.androidplatform.net") {
                    writeLogToLocal.logError("REQ-OUTSIDE: ${fixedUri.path}")
                }

                // 使用修正后的 URL 调用 assetLoader（/assets/ 帮助页等）
                return assetLoader.shouldInterceptRequest(fixedUri)
            }

            // 捕获 WebView 错误
            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                pageLoaded = true
            }

            // 捕获 WebView 错误
            override fun onReceivedError(view: WebView?, request: WebResourceRequest?, error: WebResourceError?) {
                super.onReceivedError(view, request, error)
                writeLogToLocal.logError("WebView Error: ${error?.description} URL: ${request?.url}")
            }

            // 捕获 HTTP 错误
            override fun onReceivedHttpError(view: WebView?, request: WebResourceRequest?, errorResponse: WebResourceResponse?) {
                super.onReceivedHttpError(view, request, errorResponse)
                writeLogToLocal.logError("HTTP Error: ${errorResponse?.statusCode} URL: ${request?.url}")
            }
        }

        // 捕获 WebView 错误
        webView.webChromeClient = object : WebChromeClient() {
            // 将 JS 控制台错误写入 log.txt，便于排查游戏启动失败等问题
            override fun onConsoleMessage(message: ConsoleMessage): Boolean {
                if (message.messageLevel() == ConsoleMessage.MessageLevel.ERROR) {
                    writeLogToLocal.logError(
                        "JS: ${message.message()} (${message.sourceId()}:${message.lineNumber()})"
                    )
                }
                return true
            }
        }

        return webView
    }

    // 从用户选择的文件夹导入游戏数据
    private fun importGameDataFromTree(treeUri: Uri) {
        val root = DocumentFile.fromTreeUri(this, treeUri) ?: run {
            showAlert("无法读取所选文件夹")
            return
        }

        // 寻找包含 index.html 的游戏根目录（支持选择 game 文件夹或其父文件夹）
        val source = findGameRoot(root)
        if (source == null) {
            showAlert("所选文件夹中没有找到 index.html，请选择正确的 game 文件夹")
            return
        }

        // 导入前确认
        AlertDialog.Builder(this)
            .setTitle("导入游戏数据")
            .setMessage("将游戏数据同步到应用目录（已存在且大小相同的文件会自动跳过），是否继续？")
            .setPositiveButton("继续") { _: DialogInterface?, _: Int -> doCopyGameData(source) }
            .setNegativeButton("取消", null)
            .show()
    }

    private fun doCopyGameData(source: DocumentFile) {
        val progress = ProgressDialog(this).apply {
            setMessage("正在同步游戏数据，请耐心等待…")
            setCancelable(false)
        }
        progress.show()

        Thread {
            try {
                // 增量同步：已存在且大小相同的文件跳过，只复制新增/变更的文件
                gameDir.mkdirs()
                syncDocumentTree(source, gameDir)
                writeLogToLocal.logInfo("Game data synced to ${gameDir.absolutePath}")
                runOnUiThread {
                    progress.dismiss()
                    gameWebView.loadUrl("https://appassets.androidplatform.net/game/index.html")
                }
            } catch (e: Exception) {
                writeLogToLocal.logError("Import game data failed", e)
                runOnUiThread {
                    progress.dismiss()
                    showAlert("导入失败，请查看 log.txt 日志")
                }
            }
        }.start()
    }

    private fun findGameRoot(root: DocumentFile): DocumentFile? {
        if (root.findFile("index.html") != null) return root
        for (child in root.listFiles()) {
            if (child.isDirectory && child.findFile("index.html") != null) {
                return child
            }
        }
        return null
    }

    private fun syncDocumentTree(src: DocumentFile, dest: File) {
        dest.mkdirs()
        for (child in src.listFiles()) {
            val target = File(dest, child.name)
            if (child.isDirectory) {
                syncDocumentTree(child, target)
            } else if (child.isFile) {
                // 已存在且大小相同的文件跳过（增量同步，加快重复导入）
                if (target.isFile && target.length() == child.length()) continue
                target.parentFile?.mkdirs()
                contentResolver.openInputStream(child.uri)?.use { input ->
                    FileOutputStream(target).use { out -> input.copyTo(out) }
                } ?: throw IOException("无法读取文件: ${child.name}")
            }
        }
    }

    private fun showAlert(message: String) {
        runOnUiThread {
            AlertDialog.Builder(this)
                .setTitle("提示")
                .setMessage(message)
                .setPositiveButton("确定", null)
                .show()
        }
    }

    // JS 接口：帮助页点击“导入”按钮时调用
    private inner class GameDataImportHelper {
        @JavascriptInterface
        fun importGameData() {
            runOnUiThread {
                pickGameFolder.launch(null)
            }
        }

        @JavascriptInterface
        fun checkGameData() {
            runOnUiThread {
                val url = if (File(gameDir, "index.html").isFile) {
                    "https://appassets.androidplatform.net/game/index.html"
                } else {
                    "https://appassets.androidplatform.net/assets/help.html"
                }
                gameWebView.loadUrl(url)
            }
        }
    }

    // 从外部目录提供文件
    // 注意：WebView 的 shouldInterceptRequest 对媒体（视频/音频）不支持 206 分块响应，
    // 返回 206 会导致 net::ERR_FAILED（视频黑屏/加载失败）。因此一律返回 200 完整内容，
    // 与 WebViewAssetLoader.AssetsPathHandler 的行为保持一致。
    private fun serveFile(file: File, request: WebResourceRequest): WebResourceResponse? {
        val mime = guessMimeType(file.name)
        return try {
            val headers = mapOf(
                "Content-Length" to file.length().toString()
            )
            WebResourceResponse(mime, null, 200, "OK", headers, FileInputStream(file))
        } catch (e: IOException) {
            writeLogToLocal.logError("Error serving ${file.absolutePath}", e)
            null
        }
    }

    // 根据文件名猜测 MIME 类型
    private fun guessMimeType(fileName: String): String {
        val lower = fileName.lowercase()
        return when {
            lower.endsWith(".js") -> "text/javascript"
            lower.endsWith(".css") -> "text/css"
            lower.endsWith(".json") -> "application/json"
            lower.endsWith(".html") || lower.endsWith(".htm") -> "text/html"
            lower.endsWith(".png") -> "image/png"
            lower.endsWith(".webp") -> "image/webp"
            lower.endsWith(".jpg") || lower.endsWith(".jpeg") -> "image/jpeg"
            lower.endsWith(".gif") -> "image/gif"
            lower.endsWith(".svg") -> "image/svg+xml"
            lower.endsWith(".ttf") -> "font/ttf"
            lower.endsWith(".otf") -> "font/otf"
            lower.endsWith(".woff") -> "font/woff"
            lower.endsWith(".woff2") -> "font/woff2"
            lower.endsWith(".ogg") -> "audio/ogg"
            lower.endsWith(".mp3") -> "audio/mpeg"
            lower.endsWith(".wav") -> "audio/wav"
            lower.endsWith(".m4a") -> "audio/mp4"
            lower.endsWith(".mp4") || lower.endsWith(".m4v") -> "video/mp4"
            lower.endsWith(".webm") -> "video/webm"
            lower.endsWith(".ks") || lower.endsWith(".tjs") || lower.endsWith(".txt") -> "text/plain"
            else -> MimeTypeMap.getSingleton().getMimeTypeFromExtension(
                MimeTypeMap.getFileExtensionFromUrl(fileName).lowercase()
            ) ?: "application/octet-stream"
        }
    }

    // 隐藏系统 UI
    private fun hideSystemUI() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            // Android 11+ 的新方法
            window.insetsController?.let {
                it.hide(WindowInsets.Type.systemBars())
                it.systemBarsBehavior = WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            // Android 10 及以下的旧方法
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                    View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                            or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                            or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                            or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                            or View.SYSTEM_UI_FLAG_FULLSCREEN
                    )
        }
    }

    // 视图重新聚焦时执行全屏模式
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            hideSystemUI()
        }
    }

    // 配置变化时重新隐藏系统 UI
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        hideSystemUI()
    }

    override fun onPause() {
        super.onPause()
        // 页面加载完成前 _tyrano_player 尚不存在，避免执行出错
        if (pageLoaded) {
            gameWebView.loadUrl("javascript:_tyrano_player.pauseAllAudio();")
        }
        gameWebView.onPause()
        gameWebView.pauseTimers()
    }

    override fun onResume() {
        super.onResume()
        hideSystemUI()
        if (pageLoaded) {
            gameWebView.loadUrl("javascript:_tyrano_player.resumeAllAudio();")
        }
        gameWebView.onResume()
        gameWebView.resumeTimers()
    }

    override fun onDestroy() {
        // 销毁 WebView
        gameWebView.apply {
            stopLoading()
            loadUrl("about:blank")
            clearHistory()
            removeAllViews()
            destroy()
        }
        super.onDestroy()
    }

    // 保存 WebView 状态，应对切换应用时刷新问题
    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        // 保存状态
        gameWebView.saveState(outState)
    }

    override fun onRestoreInstanceState(savedInstanceState: Bundle) {
        super.onRestoreInstanceState(savedInstanceState)
        // 恢复状态
        gameWebView.restoreState(savedInstanceState)
    }
}
