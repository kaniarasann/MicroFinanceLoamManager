# Nordic Ledger release (R8) keep rules. Conservative on purpose: release
# builds can't be exercised on a device in CI, so keep whole plugin packages
# that use reflection rather than tuning them member by member.
# Firebase, Google Sign-In, AndroidX and the Play install referrer ship their
# own consumer rules and need nothing here.

# --- flutter_local_notifications -------------------------------------------
# Scheduled notifications (and the boot receiver that restores them) are
# stored as JSON with Gson, which reflects over the plugin's model classes and
# reads generic signatures through TypeToken. Without these rules R8 strips
# them and scheduled reminders crash or vanish after a reboot.
-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
-keepattributes EnclosingMethod
-keepattributes InnerClasses
-keep class com.google.gson.reflect.TypeToken { *; }
-keep class * extends com.google.gson.reflect.TypeToken
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer
-keepclassmembers,allowobfuscation class * {
  @com.google.gson.annotations.SerializedName <fields>;
}

# --- flutter_secure_storage (MPIN hash, lock state) -------------------------
-keep class com.it_nomads.fluttersecurestorage.** { *; }
# Tink (used by the encrypted storage) references compile-only annotations.
-keep class com.google.crypto.tink.** { *; }
-dontwarn com.google.errorprone.annotations.**
-dontwarn javax.annotation.**

# --- local_auth (biometric unlock) ------------------------------------------
-keep class io.flutter.plugins.localauth.** { *; }
-keep class androidx.biometric.** { *; }

# --- Flutter embedding: deferred components are not used; Play Core is not
# on the classpath, so silence its optional references.
-dontwarn com.google.android.play.core.**
