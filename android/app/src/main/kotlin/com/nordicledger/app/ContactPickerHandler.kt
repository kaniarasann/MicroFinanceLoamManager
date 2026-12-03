package com.nordicledger.app

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import androidx.activity.result.ActivityResultLauncher
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * In-house phone-number picker (channel `com.nordicledger.app/contact_picker`).
 *
 * `pickPhone` opens the system contact picker filtered to phone numbers
 * (`ACTION_PICK` on `Phone.CONTENT_URI`; the picker lists each number
 * separately). The picker grants a temporary read on the one returned row, so
 * the app needs no READ_CONTACTS permission.
 *
 * Replies: `{ "name": String?, "number": String }`, `null` on cancel, or the
 * errors `no_activity` (nothing to launch from / another pick in flight) and
 * `query_failed` (the returned row couldn't be read).
 */
class ContactPickerHandler(
    private val context: Context,
    private val launcher: ActivityResultLauncher<Intent>,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.nordicledger.app/contact_picker"
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "pickPhone") {
            result.notImplemented()
            return
        }
        if (pending != null) {
            result.error("no_activity", "Another contact pick is in progress.", null)
            return
        }
        val intent = Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI)
        pending = result
        try {
            launcher.launch(intent)
        } catch (e: ActivityNotFoundException) {
            pending = null
            result.error("no_activity", "No contact picker is available.", null)
        } catch (e: IllegalStateException) {
            pending = null
            result.error("no_activity", "The activity is not ready.", null)
        }
    }

    /** Activity result for the launched picker. */
    fun onPickResult(resultCode: Int, data: Intent?) {
        val result = pending ?: return
        pending = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        // One-row query, but keep the content resolver off the UI thread.
        Thread {
            val reply = runCatching { queryPhone(uri) }
            mainHandler.post {
                val row = reply.getOrNull()
                if (row == null) {
                    result.error("query_failed", "Couldn't read the picked contact.", null)
                } else {
                    result.success(row)
                }
            }
        }.start()
    }

    /** Fails any in-flight pick when the engine detaches. */
    fun cancelPending() {
        pending?.error("no_activity", "The activity was detached.", null)
        pending = null
    }

    private fun queryPhone(uri: Uri): Map<String, String?>? {
        val projection = arrayOf(
            ContactsContract.CommonDataKinds.Phone.NUMBER,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
        )
        context.contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
            if (!cursor.moveToFirst()) return null
            val numberIdx = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            val nameIdx = cursor.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            if (numberIdx < 0) return null
            val number = cursor.getString(numberIdx)?.takeIf { it.isNotBlank() } ?: return null
            val name = if (nameIdx >= 0) cursor.getString(nameIdx)?.takeIf { it.isNotBlank() } else null
            return mapOf("name" to name, "number" to number)
        }
        return null
    }
}
