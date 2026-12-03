package com.nordicledger.app

import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth (BiometricPrompt) needs a FragmentActivity.
class MainActivity : FlutterFragmentActivity() {
    // Registered as a field initializer, i.e. before the activity is STARTED,
    // which registerForActivityResult requires. The callback is routed to the
    // handler created in configureFlutterEngine.
    private val contactPickLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            contactPicker?.onPickResult(result.resultCode, result.data)
        }

    private var contactPicker: ContactPickerHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val handler = ContactPickerHandler(this, contactPickLauncher)
        contactPicker = handler
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ContactPickerHandler.CHANNEL,
        ).setMethodCallHandler(handler)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            ContactPickerHandler.CHANNEL,
        ).setMethodCallHandler(null)
        contactPicker?.cancelPending()
        contactPicker = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
