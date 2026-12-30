package app.netlify.rento_crm_pune.twa

import android.content.Intent
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/// Channel used only by [shareImageDirectToWhatsAppContact] in
/// whatsapp_helper.dart — see that file's doc comment for the full
/// picture (what this does, what it does NOT guarantee, and why it
/// exists alongside the plain text-only wa.me flow).
///
/// Android's public WhatsApp intents (wa.me / whatsapp://send) only ever
/// carry TEXT — there is no supported way to also attach an image and
/// land in one specific contact's chat. WhatsApp itself (and several
/// other apps, JustDial's own app included, per the owner's own
/// screenshots) uses an undocumented extra, "jid", on a normal
/// ACTION_SEND share intent to skip its own contact-picker screen and
/// go straight to one chat. This is NOT a public API: it is not
/// guaranteed by WhatsApp, may stop working after a WhatsApp update, and
/// its exact behaviour can differ by WhatsApp version/build. When it
/// doesn't work, WhatsApp simply falls back to showing its own
/// contact-picker on top of the pre-filled image+caption share sheet —
/// never a crash, just one extra manual tap to pick the contact.
class MainActivity : FlutterActivity() {
    private val channelName = "rento/whatsapp_image_share"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).setMethodCallHandler { call, result ->
            when (call.method) {
                "shareToContact" -> {
                    try {
                        val bytes = call.argument<ByteArray>("imageBytes")
                        val caption = call.argument<String>("caption") ?: ""
                        val phone = call.argument<String>("phone")
                        val targetPackage = call.argument<String>("package") ?: "com.whatsapp"
                        if (bytes == null || phone.isNullOrEmpty()) {
                            result.error("BAD_ARGS", "imageBytes/phone missing", null)
                            return@setMethodCallHandler
                        }

                        val imagesDir = File(cacheDir, "wa_share")
                        if (!imagesDir.exists()) imagesDir.mkdirs()
                        val file = File(imagesDir, "campaign_banner.png")
                        FileOutputStream(file).use { it.write(bytes) }

                        val uri: Uri = FileProvider.getUriForFile(
                            this,
                            "$packageName.fileprovider",
                            file,
                        )

                        val intent = Intent(Intent.ACTION_SEND).apply {
                            type = "image/png"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            putExtra(Intent.EXTRA_TEXT, caption)
                            // Undocumented WhatsApp extra — see class doc comment.
                            putExtra("jid", "$phone@s.whatsapp.net")
                            setPackage(targetPackage)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SHARE_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
