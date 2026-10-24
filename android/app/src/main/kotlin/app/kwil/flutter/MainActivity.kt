package app.kwil.flutter

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.DocumentsContract
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "app.kwil.flutter/documents"
    private val createDocumentRequest = 7421
    private val pickFolderRequest = 7422
    private var createDocumentResult: MethodChannel.Result? = null
    private var pickFolderResult: MethodChannel.Result? = null
    private var pendingOpenUri: Uri? = null
    private var documentChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        pendingOpenUri = incomingUri(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        documentChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        documentChannel?.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takePendingOpenFile" -> {
                        val uri = pendingOpenUri
                        pendingOpenUri = null
                        result.success(uri?.let(::openFilePayload))
                    }
                    "createDocument" -> {
                        if (createDocumentResult != null) {
                            result.error("busy", "A save dialog is already open", null)
                        } else {
                            val name = call.argument<String>("name") ?: "Blank.txt"
                            createDocumentResult = result
                            val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                addCategory(Intent.CATEGORY_OPENABLE)
                                type = "*/*"
                                putExtra(Intent.EXTRA_TITLE, name)
                            }
                            startActivityForResult(intent, createDocumentRequest)
                        }
                    }
                    "pickFolder" -> {
                        if (pickFolderResult != null) result.error("busy", "A folder picker is already open", null)
                        else {
                            pickFolderResult = result
                            startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT_TREE), pickFolderRequest)
                        }
                    }
                    "listDirectory" -> {
                        try { result.success(listDocuments(call.argument<String>("uri")!!)) }
                        catch (error: Exception) { result.error("list_failed", error.message, null) }
                    }
                    "createItem" -> {
                        try {
                            val parent = Uri.parse(call.argument<String>("uri")!!)
                            val name = call.argument<String>("name")!!
                            val mime = if (call.argument<Boolean>("isDirectory") == true) "vnd.android.document/directory" else "text/plain"
                            val created = DocumentsContract.createDocument(contentResolver, parent, mime, name)
                            if (created == null) throw IllegalStateException("Could not create item")
                            result.success(created.toString())
                        } catch (error: Exception) { result.error("create_failed", error.message, null) }
                    }
                    "deleteItem" -> {
                        try { result.success(DocumentsContract.deleteDocument(contentResolver, Uri.parse(call.argument<String>("uri")!!))) }
                        catch (error: Exception) { result.error("delete_failed", error.message, null) }
                    }
                    "writeDocument" -> {
                        try {
                            val uri = Uri.parse(call.argument<String>("uri")!!)
                            val bytes = call.argument<ByteArray>("bytes")!!
                            contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("write_failed", error.message, null)
                        }
                    }
                    "readDocument" -> {
                        try {
                            val uri = Uri.parse(call.argument<String>("uri")!!)
                            result.success(contentResolver.openInputStream(uri)!!.use { it.readBytes() })
                        } catch (error: Exception) {
                            result.error("read_failed", error.message, null)
                        }
                    }
                    "renameDocument" -> {
                        try {
                            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.N) {
                                throw IllegalStateException("Document rename requires Android 7 or later.")
                            }
                            val uri = Uri.parse(call.argument<String>("uri")!!)
                            val name = call.argument<String>("name")!!
                            val renamed = android.provider.DocumentsContract.renameDocument(contentResolver, uri, name)
                            result.success(renamed?.toString())
                        } catch (error: Exception) {
                            result.error("rename_failed", error.message, null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = incomingUri(intent) ?: return
        pendingOpenUri = uri
        documentChannel?.invokeMethod("openIncomingFile", openFilePayload(uri))
        pendingOpenUri = null
    }

    private fun incomingUri(intent: Intent?): Uri? {
        if (intent?.action != Intent.ACTION_VIEW && intent?.action != Intent.ACTION_EDIT) {
            return null
        }
        val uri = intent.data ?: return null
        if (uri.scheme == "content" &&
            intent.flags and Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION != 0
        ) {
            val grants = intent.flags and
                (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
            try {
                contentResolver.takePersistableUriPermission(uri, grants)
            } catch (_: SecurityException) { }
        }
        return uri
    }

    private fun openFilePayload(uri: Uri): Map<String, String> = mapOf(
        "uri" to uri.toString(),
        "name" to displayName(uri),
        "mime" to (contentResolver.getType(uri) ?: intent?.type ?: "")
    )

    @Deprecated("Deprecated in Android")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == pickFolderRequest) {
            val pendingFolder = pickFolderResult ?: return
            pickFolderResult = null
            if (resultCode == Activity.RESULT_OK && data?.data != null) {
                val uri = data.data!!
                val grants = data.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                try { contentResolver.takePersistableUriPermission(uri, grants) } catch (_: SecurityException) { }
                pendingFolder.success(mapOf("uri" to uri.toString(), "name" to displayName(uri)))
            } else pendingFolder.success(null)
            return
        }
        if (requestCode != createDocumentRequest) return
        val pending = createDocumentResult ?: return
        createDocumentResult = null
        if (resultCode == Activity.RESULT_OK && data?.data != null) {
            val uri = data.data!!
            try {
                contentResolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
                )
            } catch (_: SecurityException) { }
            pending.success(mapOf("uri" to uri.toString(), "name" to displayName(uri)))
        } else {
            pending.success(null)
        }
    }

    private fun displayName(uri: Uri): String {
        contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val index = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME)
                    if (index >= 0) return cursor.getString(index)
                }
            }
        return "Blank"
    }

    private fun listDocuments(treeUriString: String): List<Map<String, Any>> {
        val treeUri = Uri.parse(treeUriString)
        val treeId = if (DocumentsContract.isDocumentUri(this, treeUri)) {
            DocumentsContract.getDocumentId(treeUri)
        } else {
            DocumentsContract.getTreeDocumentId(treeUri)
        }
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, treeId)
        val result = mutableListOf<Map<String, Any>>()
        contentResolver.query(children, arrayOf(
            DocumentsContract.Document.COLUMN_DOCUMENT_ID,
            DocumentsContract.Document.COLUMN_DISPLAY_NAME,
            DocumentsContract.Document.COLUMN_MIME_TYPE
        ), null, null, null)?.use { cursor ->
            while (cursor.moveToNext()) {
                val id = cursor.getString(0)
                val name = cursor.getString(1) ?: continue
                if (name.startsWith(".")) continue
                val mime = cursor.getString(2)
                val childUri = DocumentsContract.buildDocumentUriUsingTree(treeUri, id)
                result.add(mapOf("uri" to childUri.toString(), "name" to name,
                    "isDirectory" to (mime == DocumentsContract.Document.MIME_TYPE_DIR)))
            }
        }
        return result.sortedWith(compareByDescending<Map<String, Any>> { it["isDirectory"] as Boolean }
            .thenBy { (it["name"] as String).lowercase() })
    }

}
