package com.example.fitness_tracker

import android.content.ComponentName
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.IOException

class MainActivity : FlutterActivity() {
    private val channelName = "fitness_tracker/file_access"
    private val pickBackupRequest = 7304
    private val chooseBackupDirectoryRequest = 7305
    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingDirectoryResult: MethodChannel.Result? = null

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
                        val folder = call.argument<String>("folder")
                        if (fileName == null || mimeType == null || bytes == null) {
                            result.error("invalid_arguments", "Backup file data is incomplete.", null)
                        } else {
                            try {
                                result.success(
                                    saveBackupToDownloads(fileName, mimeType, bytes, folder),
                                )
                            } catch (error: Exception) {
                                result.error("backup_save_failed", error.message, null)
                            }
                        }
                    }

                    "chooseBackupDirectory" -> {
                        if (pendingDirectoryResult != null) {
                            result.error(
                                "picker_busy",
                                "A directory selection is already in progress.",
                                null,
                            )
                            return@setMethodCallHandler
                        }
                        pendingDirectoryResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
                            addFlags(
                                Intent.FLAG_GRANT_READ_URI_PERMISSION or
                                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION or
                                    Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION,
                            )
                            // Open the picker at the top of the shared storage.
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                putExtra(
                                    DocumentsContract.EXTRA_INITIAL_URI,
                                    DocumentsContract.buildDocumentUri(
                                        "com.android.externalstorage.documents",
                                        "primary:",
                                    ),
                                )
                            }
                        }
                        try {
                            startActivityForResult(intent, chooseBackupDirectoryRequest)
                        } catch (error: Exception) {
                            pendingDirectoryResult = null
                            result.error("directory_picker_unavailable", error.message, null)
                        }
                    }

                    "canChooseBackupDirectory" -> {
                        result.success(
                            Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
                                .resolveActivity(packageManager) != null,
                        )
                    }

                    "getBackupDirectory" -> {
                        result.success(backupTree()?.toString())
                    }

                    "saveExcelBackup" -> {
                        val folder = call.argument<String>("folder")
                        val fileName = call.argument<String>("fileName")
                        val mimeType = call.argument<String>("mimeType")
                        val bytes = call.argument<ByteArray>("bytes")
                        if (folder == null || fileName == null || mimeType == null || bytes == null) {
                            result.error("invalid_arguments", "Backup file data is incomplete.", null)
                        } else {
                            try {
                                result.success(saveExcelBackup(folder, fileName, mimeType, bytes))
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
                        // Photo pickers also claim this request, but cannot open
                        // spreadsheets and can loop when the system picker is off.
                        val (photoPickers, fileApps) = packageManager
                            .queryIntentActivities(intent, 0)
                            .map { it.activityInfo }
                            .partition {
                                it.packageName.contains("photo", ignoreCase = true) ||
                                    it.packageName.endsWith("providers.media.module")
                            }
                        if (fileApps.isEmpty()) {
                            pendingPickResult = null
                            result.error("file_picker_unavailable", "No file manager found.", null)
                            return@setMethodCallHandler
                        }
                        val chooser = Intent.createChooser(intent, null).putExtra(
                            Intent.EXTRA_EXCLUDE_COMPONENTS,
                            photoPickers
                                .map { ComponentName(it.packageName, it.name) }
                                .toTypedArray(),
                        )
                        try {
                            startActivityForResult(chooser, pickBackupRequest)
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
        if (requestCode == chooseBackupDirectoryRequest) {
            handleBackupDirectoryResult(resultCode, data)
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

    private fun handleBackupDirectoryResult(resultCode: Int, data: Intent?) {
        val result = pendingDirectoryResult ?: return
        pendingDirectoryResult = null
        if (resultCode != RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }

        try {
            val uri = data.data!!
            val flags = data.flags and
                (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            contentResolver.takePersistableUriPermission(uri, flags)
            getSharedPreferences("fitness_tracker_backups", MODE_PRIVATE)
                .edit()
                .putString("tree_uri", uri.toString())
                .apply()
            result.success(uri.toString())
        } catch (error: Exception) {
            result.error("directory_permission_failed", error.message, null)
        }
    }

    private data class BackupDocument(
        val uri: Uri,
        val id: String,
        val name: String,
        val isDirectory: Boolean,
        val modifiedAt: Long,
    )

    /** The chosen backup folder, or null if none is chosen or it is gone. */
    private fun backupTree(): Uri? {
        val stored = getSharedPreferences("fitness_tracker_backups", MODE_PRIVATE)
            .getString("tree_uri", null) ?: return null
        val tree = Uri.parse(stored)
        val writable = contentResolver.persistedUriPermissions
            .any { it.uri == tree && it.isWritePermission }
        if (!writable) return null
        return try {
            val root = DocumentsContract.buildDocumentUriUsingTree(
                tree,
                DocumentsContract.getTreeDocumentId(tree),
            )
            contentResolver.query(
                root,
                arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID),
                null,
                null,
                null,
            )?.use { if (it.moveToFirst()) tree else null }
        } catch (error: Exception) {
            null
        }
    }

    private fun children(tree: Uri, parentId: String): List<BackupDocument> {
        val documents = mutableListOf<BackupDocument>()
        contentResolver.query(
            DocumentsContract.buildChildDocumentsUriUsingTree(tree, parentId),
            arrayOf(
                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                DocumentsContract.Document.COLUMN_MIME_TYPE,
                DocumentsContract.Document.COLUMN_LAST_MODIFIED,
            ),
            null,
            null,
            null,
        )?.use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.getString(0)
                documents.add(
                    BackupDocument(
                        uri = DocumentsContract.buildDocumentUriUsingTree(tree, id),
                        id = id,
                        name = cursor.getString(1),
                        isDirectory =
                            cursor.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR,
                        modifiedAt = cursor.getLong(3),
                    ),
                )
            }
        }
        return documents
    }

    private fun listFolderBackups(): List<Map<String, String>> {
        val tree = backupTree() ?: return emptyList()
        val found = mutableListOf<Pair<String, BackupDocument>>()
        for (entry in children(tree, DocumentsContract.getTreeDocumentId(tree))) {
            if (entry.isDirectory) {
                children(tree, entry.id).forEach { found.add("${entry.name}/${it.name}" to it) }
            } else {
                found.add(entry.name to entry)
            }
        }
        return found
            .filter { !it.second.isDirectory && it.first.endsWith(".xlsx", ignoreCase = true) }
            .sortedByDescending { it.second.modifiedAt }
            .map { mapOf("name" to it.first, "uri" to it.second.uri.toString()) }
    }

    private fun listExcelBackups(): List<Map<String, String>> {
        val backups = mutableListOf<Map<String, String>>()
        backups.addAll(listFolderBackups())
        // Backups written by earlier versions stay selectable.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val projection = arrayOf(
                MediaStore.MediaColumns.DISPLAY_NAME,
                MediaStore.MediaColumns._ID,
                MediaStore.MediaColumns.RELATIVE_PATH,
            )
            val baseFolder = "${Environment.DIRECTORY_DOWNLOADS}/FitnessTracker/"
            val selection =
                "${MediaStore.MediaColumns.RELATIVE_PATH} LIKE ? AND ${MediaStore.MediaColumns.DISPLAY_NAME} LIKE ?"
            val selectionArgs = arrayOf(
                "$baseFolder%",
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
                val pathIndex =
                    cursor.getColumnIndexOrThrow(MediaStore.MediaColumns.RELATIVE_PATH)
                while (cursor.moveToNext()) {
                    val id = cursor.getLong(idIndex)
                    val uri = Uri.withAppendedPath(
                        MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                        id.toString(),
                    )
                    backups.add(
                        mapOf(
                            "name" to
                                cursor.getString(pathIndex).removePrefix(baseFolder) +
                                cursor.getString(nameIndex),
                            "uri" to uri.toString(),
                        ),
                    )
                }
            }
        } else {
            val documents = getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS)
            documents
                ?.walkTopDown()
                ?.maxDepth(2)
                ?.filter { it.isFile && it.extension.equals("xlsx", ignoreCase = true) }
                ?.sortedByDescending { it.lastModified() }
                ?.forEach { file ->
                    backups.add(
                        mapOf(
                            "name" to file.relativeTo(documents).path,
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

    private fun saveBackupToDownloads(
        fileName: String,
        mimeType: String,
        bytes: ByteArray,
        folder: String? = null,
    ): String {
        val subfolder = if (folder == null) "" else "/$folder"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, fileName)
                put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
                put(MediaStore.MediaColumns.RELATIVE_PATH, "${Environment.DIRECTORY_DOWNLOADS}/FitnessTracker$subfolder")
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
            return "Downloads/FitnessTracker$subfolder/$fileName"
        }

        val documents = getExternalFilesDir(Environment.DIRECTORY_DOCUMENTS)
            ?: throw IOException("App documents storage is unavailable.")
        val directory = if (folder == null) documents else File(documents, folder)
        if (!directory.exists() && !directory.mkdirs()) {
            throw IOException("Could not create the backup directory.")
        }
        val file = File(directory, fileName)
        file.writeBytes(bytes)
        return file.absolutePath
    }

    private fun saveExcelBackup(
        folder: String,
        fileName: String,
        mimeType: String,
        bytes: ByteArray,
    ): String {
        val tree = backupTree() ?: throw IOException("No backup folder is selected.")
        val rootId = DocumentsContract.getTreeDocumentId(tree)
        val directoryUri = children(tree, rootId)
            .firstOrNull { it.isDirectory && it.name.equals(folder, ignoreCase = true) }
            ?.uri
            ?: DocumentsContract.createDocument(
                contentResolver,
                DocumentsContract.buildDocumentUriUsingTree(tree, rootId),
                DocumentsContract.Document.MIME_TYPE_DIR,
                folder,
            )
            ?: throw IOException("Could not create the profile folder.")
        val fileUri = DocumentsContract.createDocument(
            contentResolver,
            directoryUri,
            mimeType,
            fileName,
        ) ?: throw IOException("Could not create the backup in the selected folder.")
        try {
            contentResolver.openOutputStream(fileUri)?.use { it.write(bytes) }
                ?: throw IOException("Could not open the selected backup folder.")
        } catch (error: Exception) {
            DocumentsContract.deleteDocument(contentResolver, fileUri)
            throw error
        }
        return "${rootId.substringAfter(':')}/$folder/$fileName"
    }
}
