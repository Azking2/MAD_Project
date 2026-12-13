package ph.edu.cityfish.city_fish_lister_app

import android.content.Context
import android.graphics.Paint
import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.print.pdf.PrintedPdfDocument
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.FileOutputStream
import java.util.UUID

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val pending = getSharedPreferences("pending-listings", Context.MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "listlink/device").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "reserve" -> {
                        val payload = requireNotNull(call.argument<String>("payload"))
                        val id = pending.getString(payload, null) ?: UUID.randomUUID().toString().also {
                            check(pending.edit().putString(payload, it).commit()) { "Could not persist retry ID." }
                        }
                        result.success(id)
                    }
                    "confirm" -> {
                        val payload = requireNotNull(call.argument<String>("payload"))
                        if (pending.getString(payload, null) == call.argument<String>("id")) {
                            check(pending.edit().remove(payload).commit()) { "Could not clear retry ID." }
                        }
                        result.success(null)
                    }
                    "print" -> {
                        val title = requireNotNull(call.argument<String>("title"))
                        val lines = requireNotNull(call.argument<List<String>>("lines"))
                        val manager = getSystemService(Context.PRINT_SERVICE) as PrintManager
                        val receiptHeight = (lines.size * 320 + 500).coerceAtLeast(2000).coerceAtMost(14000)
                        val attributes = PrintAttributes.Builder()
                            .setMediaSize(PrintAttributes.MediaSize("LISTLINK_RECEIPT_80MM", "Receipt (80 mm)", 3150, receiptHeight))
                            .setMinMargins(PrintAttributes.Margins(120, 120, 120, 120))
                            .build()
                        manager.print(title, ReceiptDocument(this, title, lines), attributes)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("device_error", e.message ?: "Device operation failed.", null)
            }
        }
    }

}

private class ReceiptDocument(val context: Context, val title: String, val lines: List<String>) : PrintDocumentAdapter() {
    private lateinit var attributes: PrintAttributes

    override fun onLayout(old: PrintAttributes?, new: PrintAttributes, cancel: CancellationSignal,
                          result: LayoutResultCallback, extras: Bundle?) {
        if (cancel.isCanceled) { result.onLayoutCancelled(); return }
        attributes = new
        result.onLayoutFinished(PrintDocumentInfo.Builder(title).setPageCount(1)
            .setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).build(), old != new)
    }

    override fun onWrite(pages: Array<out PageRange>, destination: ParcelFileDescriptor, cancel: CancellationSignal,
                         result: WriteResultCallback) {
        if (cancel.isCanceled) { result.onWriteCancelled(); return }
        try {
            val document = PrintedPdfDocument(context, attributes)
            try {
                val page = document.startPage(0)
                val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { textSize = 12f }
                val left = document.pageContentRect.left.toFloat()
                var y = document.pageContentRect.top.toFloat() + 16f
                for (line in lines) {
                    paint.textSize = 12f
                    val width = paint.measureText(line)
                    if (width > document.pageContentRect.width()) paint.textSize *= document.pageContentRect.width() / width
                    page.canvas.drawText(line, left, y, paint)
                    y += 18f
                }
                document.finishPage(page)
                FileOutputStream(destination.fileDescriptor).use { document.writeTo(it) }
            } finally { document.close() }
            result.onWriteFinished(arrayOf(PageRange(0, 0)))
        } catch (e: Exception) { result.onWriteFailed(e.message ?: "Could not render receipt.") }
    }
}
