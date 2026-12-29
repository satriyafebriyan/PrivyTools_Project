package com.satriyafebriyan.privytools

import android.graphics.Color
import android.graphics.pdf.PdfDocument
import android.os.Handler
import android.os.Looper
import android.view.View
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebView
import android.webkit.WebViewClient
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val HTML_TO_PDF_CHANNEL = "privytools/html_to_pdf"
        private const val MAX_PDF_PAGES = 80
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            HTML_TO_PDF_CHANNEL
        ).setMethodCallHandler { call, result ->
            if (call.method == "renderHtmlToPdf") {
                val html = call.argument<String>("html")
                val pageWidthPt = call.argument<Double>("pageWidthPt") ?: 595.28
                val pageHeightPt = call.argument<Double>("pageHeightPt") ?: 841.89

                if (html.isNullOrEmpty()) {
                    result.error("INVALID_ARGS", "HTML content is empty", null)
                    return@setMethodCallHandler
                }

                renderHtmlToPdfOnUiThread(html, pageWidthPt, pageHeightPt, result)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun renderHtmlToPdfOnUiThread(
        html: String,
        pageWidthPt: Double,
        pageHeightPt: Double,
        result: MethodChannel.Result
    ) {
        val mainHandler = Handler(Looper.getMainLooper())
        mainHandler.post {
            try {
                WebView.enableSlowWholeDocumentDraw()
                val webView = WebView(this)
                webView.setBackgroundColor(Color.WHITE)

                // Strictly offline & sandboxed: no JS, no network, no local file access.
                val settings = webView.settings
                settings.javaScriptEnabled = false
                settings.blockNetworkLoads = true
                settings.allowFileAccess = false
                settings.allowContentAccess = false
                settings.loadWithOverviewMode = false
                settings.useWideViewPort = true

                // Render at 1.5x density for crisp tables, borders, and embedded images.
                val renderScale = 1.5f
                val pageW = max(250, pageWidthPt.roundToInt())
                val pageH = max(250, pageHeightPt.roundToInt())
                val viewWidthPx = (pageW * renderScale).roundToInt()
                val pageHeightPx = (pageH * renderScale).roundToInt()

                var completed = false

                fun finishWithError(code: String, msg: String) {
                    if (completed) return
                    completed = true
                    try {
                        webView.destroy()
                    } catch (_: Exception) {
                    }
                    result.error(code, msg, null)
                }

                // Guard timeout (20s) so WebView never hangs indefinitely.
                mainHandler.postDelayed({
                    finishWithError("TIMEOUT", "WebView HTML rendering timed out.")
                }, 20_000L)

                webView.webViewClient = object : WebViewClient() {
                    override fun onReceivedError(
                        view: WebView?,
                        request: WebResourceRequest?,
                        error: WebResourceError?
                    ) {
                        if (request?.isForMainFrame == true) {
                            finishWithError("WEBVIEW_ERROR", "Failed to render HTML document.")
                        }
                    }

                    override fun onPageFinished(view: WebView?, url: String?) {
                        if (completed || view == null) return

                        // Measure initial width so WebView computes document height cleanly.
                        val widthSpec = View.MeasureSpec.makeMeasureSpec(
                            viewWidthPx,
                            View.MeasureSpec.EXACTLY
                        )
                        val unspecHeight = View.MeasureSpec.makeMeasureSpec(
                            0,
                            View.MeasureSpec.UNSPECIFIED
                        )
                        view.measure(widthSpec, unspecHeight)
                        view.layout(0, 0, viewWidthPx, max(pageHeightPx, view.measuredHeight))

                        // Wait briefly for images & CSS tables to finish layout.
                        mainHandler.postDelayed({
                            if (completed) return@postDelayed
                            completed = true
                            try {
                                view.measure(widthSpec, unspecHeight)
                                val contentHeightPx = max(
                                    pageHeightPx,
                                    max(
                                        view.measuredHeight,
                                        (view.contentHeight * view.scale).roundToInt()
                                    )
                                )
                                view.layout(0, 0, viewWidthPx, contentHeightPx)

                                val totalPages = min(
                                    MAX_PDF_PAGES,
                                    max(1, ceil(contentHeightPx.toDouble() / pageHeightPx.toDouble()).toInt())
                                )

                                val pdfDocument = PdfDocument()
                                try {
                                    for (pageIndex in 0 until totalPages) {
                                        val pageInfo = PdfDocument.PageInfo.Builder(
                                            pageW,
                                            pageH,
                                            pageIndex + 1
                                        ).create()
                                        val page = pdfDocument.startPage(pageInfo)
                                        val canvas = page.canvas
                                        canvas.drawColor(Color.WHITE)
                                        canvas.save()
                                        canvas.scale(1f / renderScale, 1f / renderScale)
                                        canvas.translate(0f, -(pageIndex * pageHeightPx).toFloat())
                                        view.draw(canvas)
                                        canvas.restore()
                                        pdfDocument.finishPage(page)
                                    }

                                    val outStream = ByteArrayOutputStream()
                                    pdfDocument.writeTo(outStream)
                                    result.success(outStream.toByteArray())
                                } finally {
                                    pdfDocument.close()
                                }
                            } catch (e: Exception) {
                                result.error("PDF_RENDER_ERROR", e.message ?: "Failed to render PDF", null)
                            } finally {
                                try {
                                    view.destroy()
                                } catch (_: Exception) {
                                }
                            }
                        }, 160L)
                    }
                }

                webView.loadDataWithBaseURL(null, html, "text/html", "UTF-8", null)
            } catch (e: Exception) {
                result.error("WEBVIEW_INIT_ERROR", e.message ?: "WebView unavailable", null)
            }
        }
    }
}
