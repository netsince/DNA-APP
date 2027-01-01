package com.netsince.dna

import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import java.io.File
import java.io.FileInputStream

/// 把文件发布到「公共下载目录」，让用户在系统文件管理器里能找到。
///
/// 为什么必须走原生：path_provider 的 `getDownloadsDirectory()` 在 Android 上
/// 没有实现（直接抛 UnsupportedError），Dart 侧写不到公共目录。Android 10 起
/// 写公共目录要走 MediaStore，这只能在原生侧做。
object PublicDownloads {
    private const val SUB_DIR = "DNA"

    /// 把 [sourcePath] 复制进 `Download/DNA/`，返回可读的展示路径。
    ///
    /// - API 29+：MediaStore 插入（不需要任何权限）；
    /// - API < 29：直接写到外部存储的 Download 目录（需要 WRITE_EXTERNAL_STORAGE，
    ///   调用方在本包里已声明）。
    fun publish(context: Context, sourcePath: String, fileName: String): String {
        val source = File(sourcePath)
        require(source.exists()) { "source not found: $sourcePath" }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            return publishViaMediaStore(context, source, fileName)
        }
        return publishLegacy(source, fileName)
    }

    /// 删掉除最近 [keep] 个之外的同名前缀备份。按文件名倒序（文件名带日期）。
    fun prune(context: Context, prefix: String, keep: Int) {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                pruneViaMediaStore(context, prefix, keep)
            } else {
                pruneLegacy(prefix, keep)
            }
        } catch (_: Exception) {
            // 清理失败不影响备份本身
        }
    }

    private fun publishViaMediaStore(context: Context, source: File, fileName: String): String {
        val resolver = context.contentResolver
        val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val values = ContentValues().apply {
            put(MediaStore.Downloads.DISPLAY_NAME, fileName)
            put(MediaStore.Downloads.MIME_TYPE, "application/zip")
            put(MediaStore.Downloads.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS + "/" + SUB_DIR)
            put(MediaStore.Downloads.IS_PENDING, 1)
        }
        val uri: Uri = resolver.insert(collection, values)
            ?: throw IllegalStateException("MediaStore insert failed")
        try {
            resolver.openOutputStream(uri)?.use { out ->
                FileInputStream(source).use { input -> input.copyTo(out) }
            } ?: throw IllegalStateException("openOutputStream failed")
            values.clear()
            values.put(MediaStore.Downloads.IS_PENDING, 0)
            resolver.update(uri, values, null, null)
        } catch (e: Exception) {
            // 写失败要撤掉这条占位记录，否则会留下一个 0 字节文件。
            runCatching { resolver.delete(uri, null, null) }
            throw e
        }
        return "Download/$SUB_DIR/$fileName"
    }

    private fun pruneViaMediaStore(context: Context, prefix: String, keep: Int) {
        val resolver = context.contentResolver
        val collection = MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
        val projection = arrayOf(MediaStore.Downloads._ID, MediaStore.Downloads.DISPLAY_NAME)
        val selection =
            "${MediaStore.Downloads.RELATIVE_PATH} LIKE ? AND ${MediaStore.Downloads.DISPLAY_NAME} LIKE ?"
        val args = arrayOf("${Environment.DIRECTORY_DOWNLOADS}/$SUB_DIR%", "$prefix%")
        val found = mutableListOf<Pair<Long, String>>()
        resolver.query(collection, projection, selection, args, null)?.use { cursor ->
            val idCol = cursor.getColumnIndexOrThrow(MediaStore.Downloads._ID)
            val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Downloads.DISPLAY_NAME)
            while (cursor.moveToNext()) {
                found.add(cursor.getLong(idCol) to cursor.getString(nameCol))
            }
        }
        // 文件名里带日期，字典序即时间序：保留最后 keep 个。
        found.sortBy { it.second }
        if (found.size <= keep) return
        for (i in 0 until found.size - keep) {
            val uri = ContentUris.withAppendedId(collection, found[i].first)
            runCatching { resolver.delete(uri, null, null) }
        }
    }

    @Suppress("DEPRECATION")
    private fun publishLegacy(source: File, fileName: String): String {
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            SUB_DIR,
        )
        if (!dir.exists()) dir.mkdirs()
        val target = File(dir, fileName)
        source.inputStream().use { input -> target.outputStream().use { out -> input.copyTo(out) } }
        return target.absolutePath
    }

    @Suppress("DEPRECATION")
    private fun pruneLegacy(prefix: String, keep: Int) {
        val dir = File(
            Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS),
            SUB_DIR,
        )
        val files = dir.listFiles { f -> f.isFile && f.name.startsWith(prefix) } ?: return
        if (files.size <= keep) return
        val sorted = files.sortedBy { it.name }
        for (i in 0 until sorted.size - keep) {
            runCatching { sorted[i].delete() }
        }
    }
}
