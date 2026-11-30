package id.kosman

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Bundle
import android.provider.MediaStore
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class MainActivity : FlutterActivity() {
    private var photoResult: MethodChannel.Result? = null
    private var photoFile: File? = null
    private val cameraRequest = 7432

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "id.kosman/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "openWhatsApp" -> {
                        val uri = Uri.parse(call.argument<String>("uri") ?: "")
                        if (uri.scheme != "https" || uri.host != "wa.me") {
                            result.error("INVALID", "Alamat WhatsApp tidak valid.", null)
                        } else {
                            val opened = listOf("com.whatsapp", "com.whatsapp.w4b", null).any { pkg ->
                                try {
                                    val intent = Intent(Intent.ACTION_VIEW, uri)
                                    if (pkg != null) intent.setPackage(pkg)
                                    startActivity(intent)
                                    true
                                } catch (_: Exception) { false }
                            }
                            if (opened) result.success(true) else result.error("UNAVAILABLE", "WhatsApp tidak dapat dibuka.", null)
                        }
                    }
                    "takePhoto" -> startCamera(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun startCamera(result: MethodChannel.Result) {
        if (photoResult != null) {
            result.error("BUSY", "Kamera sedang digunakan.", null)
            return
        }
        try {
            val directory = File(cacheDir, "photos").apply { mkdirs() }
            val file = File.createTempFile("kosman-", ".jpg", directory)
            photoFile = file
            val uri = FileProvider.getUriForFile(this, "${packageName}.photos", file)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("Foto", uri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            }
            photoResult = result
            startActivityForResult(intent, cameraRequest)
        } catch (_: Exception) {
            photoFile?.delete()
            photoFile = null
            photoResult = null
            result.error("CAMERA", "Kamera tidak dapat dibuka.", null)
        }
    }

    @Deprecated("External camera activity result")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != cameraRequest) return
        val pending = photoResult
        val file = photoFile
        photoResult = null
        photoFile = null
        try {
            if (resultCode != Activity.RESULT_OK || file == null) {
                pending?.success(null)
                return
            }
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / sample > 2048) sample *= 2
            val bitmap = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample })
                ?: throw IllegalArgumentException("Foto kosong")
            val bytes = ByteArrayOutputStream().use { buffer ->
                bitmap.compress(Bitmap.CompressFormat.JPEG, 82, buffer)
                bitmap.recycle()
                buffer.toByteArray()
            }
            if (bytes.isEmpty() || bytes.size > 5 * 1024 * 1024) pending?.error("SIZE", "Ukuran foto tidak sesuai.", null)
            else pending?.success(mapOf("name" to "Foto-${System.currentTimeMillis()}.jpg", "bytes" to bytes))
        } catch (_: Exception) {
            pending?.error("PHOTO", "Foto gagal dibaca.", null)
        } finally {
            file?.delete()
        }
    }
}
