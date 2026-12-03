package com.example.fitness_tracker

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

class MainActivity : FlutterActivity() {
    private val channelName = "fitness_tracker/file_access"
    private val pickBackupRequest = 7304
    private var pendingPickResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "listExcelBackups" -> {
                        try {
                            result.success(listExcelBackups())
                        } catch (error: Exception) {
                            result.error("backup_list_failed", error.message, null)
                        }
                    }

                    "readExcelBackup" -> {
                        val uri = call.argument<String>("uri")
                        if (uri == null) {
                            result.error("invalid_arguments", "Backup URI is missing.", null)
                        } else {
                            try {
                                result.success(readBackup(Uri.parse(uri)))
                            } catch (error: Exception) {
                                result.error("backup_read_failed", error.message, null)
                            }
                        }
                    }

                    "saveBackupToDownloads" -> {
                        val fileName = call.argument<String>("fileName")
                        val mimeType = call.argument<String>("mimeType")
                        val bytes = call.argument<ByteArray>("bytes")
                        if (fileName == null || mimeType == null || bytes == null) {
                            result.error("invalid_arguments", "Backup file data is incomplete.", null)
                        } else {
                            try {
                                result.success(saveBackupToDownloads(fileName, mimeType, bytes))
                            } catch (error: Exception) {
                                result.error("backup_save_failed", error.message, null)
                            }
                        }
                    }

                    "pickBackupFile" -> {
                        if (pendingPickResult != null) {
                            result.error("picker_busy", "A file selection is already in progress.", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                            type = "*/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                            putExtra(
                                Intent.EXTRA_MIME_TYPES,
                                arrayOf(
                                    "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                                    "application/zip",
                                ),
                            )
                        }
                        try {
                            startActivityForResult(intent, pickBackupRequest)
                        } catch (error: Exception) {
                            pendingPickResult = null
                            result.error("file_picker_unavailable", error.message, null)
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == pickBackupRequest) {
            handleBackupPickerResult(resultCode, data)
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun handleBackupPickerResult(resultCode: Int, data: Intent?) {
        val result = pendingPickResult ?: return
        pendingPickResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }

        try {
            val bytes = contentResolver.openInputStream(data.data!!)?.use { it.readBytes() }
                ?: throw IOException("The selected file could not be read.")
            result.success(bytes)
        } catch (error: Exception) {
            result.error("file_read_failed", error.message, null)
        }
    }

    private fun listExcelBackups(): List<Map<String, String>> {
        val backups = mutableListOf<Map<String, String>>()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val projection = arrayOf(
                MediaStore.MediaColumns.DISPLAY_NAME,
                MediaStore.MediaColumns._ID,
            )
            val selection =
                "${MediaStore.MediaColumns.RELATIVE_PATH} = ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ?"
            val selectionArgs = arrayOf(
                "${Environment.DIRECTORY_DOWNLOADS}/FitnessTracker/",
                "%.xlsx",
            )
            contentResolver.query(
                MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                projection,
                selection,
                selectionArgs,
                "${MediaStore.MediaColumns.DATE_ADDED} DESC",
            )?.use { cursor ->
                val nameIndex = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.DISPLAY_NAME)
                val idIndex = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idIndex)
                    val uri = Uri.withAppendedPath(
                        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                        id.toString(),
                    )
                    backups.add(
                        mapOf(
                            "name" to cursor.getString(nameIndex),
                            "uri" to uri.toString(),
                        ),
                    )
                }
            }
        } else {
            getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS)
                ?.listFiles()
                ?.filter { it.isFile && it.extension.equals("xlsx", ignoreCase = true) }
                ?.sortedByDescending { it.lastModified() }
                ?.forEach { file ->
                    backups.add(
                        mapOf(
                            "name" to file.name,
                            "uri" to Uri.fromFile(file).toString(),
                        ),
                    )
                }
        }
        return backups
    }

    private fun readBackup(uri: Uri): ByteArray {
        val input = if (uri.scheme == "file") {
            File(uri.path ?: throw IOException("Backup path is missing.")).inputStream()
        } else {
            contentResolver.openInputStream(uri)
                ?: throw IOException("The selected backup could not be opened.")
        }
        return input.use { it.readBytes() }
    }

    private fun saveBackupToDownloads(fileName: String, mimeType: String, bytes: ByteArray): String {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/FitnessTracker")
                put(MediaStore.MediaColumns.IS_PENDING, 1)
            }
            val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                ?: throw IOException("Could not create the backup in Downloads.")
            try {
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IOException("Could not open the backup destination.")
                val published = ContentValues().apply {
                    put(MediaStore.MediaColumns.IS_PENDING, 0)
                }
                contentResolver.update(uri, published, null, null)
            } catch (error: Exception) {
                contentResolver.delete(uri, null, null)
                throw error
            }
            return "Downloads/FitnessTracker/$fileName"
        }

        val directory = getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS)
            ?: throw IOException("App documents storage is unavailable.")
        if (!directory.exists() && !directory.mkdirs()) {
            throw IOException("Could not create the backup directory.")
        }
        val file = File(directory, fileName)
        file.writeBytes(bytes)
        return file.absolutePath
    }
}
