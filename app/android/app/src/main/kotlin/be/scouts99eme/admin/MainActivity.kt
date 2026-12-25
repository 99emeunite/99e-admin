package be.scouts99eme.admin

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "admin-scouts/pdf").setMethodCallHandler { call, result ->
            if (call.method != "pages") return@setMethodCallHandler result.notImplemented()
            val pdf = call.argument<ByteArray>("pdf")!!
            val maxPages = call.argument<Int>("maxPages")!!
            val side = call.argument<Int>("side")!!
            thread {
                try {
                    val pages = drawPages(pdf, maxPages, side)
                    runOnUiThread { result.success(pages) }
                } catch (e: Throwable) {
                    // A file that is no PDF, one under a password, or a page too large for the memory.
                    runOnUiThread { result.error("pdf", e.toString(), null) }
                }
            }
        }
    }

    private fun drawPages(pdf: ByteArray, maxPages: Int, side: Int): List<ByteArray> {
        // PdfRenderer reads a file, not bytes.
        val file = File.createTempFile("receipt", ".pdf", cacheDir)
        try {
            file.writeBytes(pdf)
            ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { descriptor ->
                PdfRenderer(descriptor).use { renderer ->
                    return (0 until minOf(renderer.pageCount, maxPages)).map { index ->
                        renderer.openPage(index).use { page -> draw(page, side) }
                    }
                }
            }
        } finally {
            file.delete()
        }
    }

    private fun draw(page: PdfRenderer.Page, side: Int): ByteArray {
        val scale = side.toFloat() / maxOf(page.width, page.height)
        val bitmap = Bitmap.createBitmap(
            maxOf(1, (page.width * scale).toInt()),
            maxOf(1, (page.height * scale).toInt()),
            Bitmap.Config.ARGB_8888,
        )
        // A PDF draws its ink only: without the paper, a JPEG would be black.
        bitmap.eraseColor(Color.WHITE)
        page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
        val jpeg = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 85, jpeg)
        bitmap.recycle()
        return jpeg.toByteArray()
    }
}
