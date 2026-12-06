package com.vitap.vitap_nexus_app

import android.content.ContentValues
import android.content.Context
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File

/** Saves a picture into the phone's gallery (Pictures/VITAP Nexus). Nothing is shared with other apps. */
object GallerySave {
    private const val FOLDER = "VITAP Nexus"

    fun save(ctx: Context, bytes: ByteArray, name: String): Boolean {
        val safe = name.filter { it.isLetterOrDigit() || it == '_' || it == '-' }.ifEmpty { "nexus_photo" }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val resolver = ctx.contentResolver
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, "$safe.jpg")
                    put(MediaStore.Images.Media.MIME_TYPE, "image/jpeg")
                    put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/$FOLDER")
                    put(MediaStore.Images.Media.IS_PENDING, 1)
                }
                val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values) ?: return false
                val out = resolver.openOutputStream(uri)
                if (out == null) {
                    resolver.delete(uri, null, null)
                    return false
                }
                out.use { it.write(bytes) }
                values.clear()
                values.put(MediaStore.Images.Media.IS_PENDING, 0)
                resolver.update(uri, values, null, null)
                true
            } else {
                @Suppress("DEPRECATION")
                val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), FOLDER)
                dir.mkdirs()
                val file = File(dir, "$safe.jpg")
                file.writeBytes(bytes)
                MediaScannerConnection.scanFile(ctx, arrayOf(file.path), arrayOf("image/jpeg"), null)
                true
            }
        } catch (_: Exception) {
            false
        }
    }
}
