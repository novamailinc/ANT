package store.novamail.ant

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Native secure store for ANT.
 *
 * Seed words and node credentials are encrypted with an AES key that
 * lives in the Android Keystore and never leaves it. Ciphertext sits
 * in private preferences. Plain values are never logged.
 *
 * Biometric unlock uses the system prompt. Seed screens set
 * FLAG_SECURE so screenshots and recordings are blocked.
 */
class MainActivity : FlutterFragmentActivity() {

    private val channelName = "store.novamail.ant/secure"
    private val keyAlias = "ant_secure_store_key"
    private val prefsName = "ant_secure_store"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        EmbeddedNodeChannel(this).register(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "hasSeed" -> result.success(readValue("seed") != null)
                        "storeSeed" -> {
                            val words = call.argument<String>("words") ?: ""
                            storeValue("seed", words)
                            result.success(null)
                        }
                        "readSeed" -> result.success(readValue("seed"))
                        "deleteSeed" -> {
                            deleteValue("seed")
                            result.success(null)
                        }
                        "storeSecret" -> {
                            val key = call.argument<String>("key") ?: ""
                            val value = call.argument<String>("value") ?: ""
                            storeValue("secret_$key", value)
                            result.success(null)
                        }
                        "readSecret" -> {
                            val key = call.argument<String>("key") ?: ""
                            result.success(readValue("secret_$key"))
                        }
                        "deleteSecret" -> {
                            val key = call.argument<String>("key") ?: ""
                            deleteValue("secret_$key")
                            result.success(null)
                        }
                        "biometricAvailable" -> result.success(biometricAvailable())
                        "authenticate" -> {
                            val title = call.argument<String>("title") ?: "Unlock ANT"
                            val subtitle = call.argument<String>("subtitle") ?: ""
                            authenticate(title, subtitle, result)
                        }
                        "setSecureScreen" -> {
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            runOnUiThread {
                                if (enabled) {
                                    window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                                } else {
                                    window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                                }
                            }
                            result.success(null)
                        }
                        else -> result.notImplemented()
                    }
                } catch (error: Exception) {
                    // Error text only. Never include the value itself.
                    result.error("secure_store_error", "Secure store failed.", null)
                }
            }
    }

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore")
        keyStore.load(null)
        val existing = keyStore.getKey(keyAlias, null) as? SecretKey
        if (existing != null) return existing
        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            "AndroidKeyStore"
        )
        val spec = KeyGenParameterSpec.Builder(
            keyAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        generator.init(spec)
        return generator.generateKey()
    }

    private fun storeValue(name: String, value: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val iv = cipher.iv
        val encrypted = cipher.doFinal(value.toByteArray(Charsets.UTF_8))
        val prefs = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(name + "_iv", Base64.encodeToString(iv, Base64.NO_WRAP))
            .putString(name + "_data", Base64.encodeToString(encrypted, Base64.NO_WRAP))
            .apply()
    }

    private fun readValue(name: String): String? {
        val prefs = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        val ivText = prefs.getString(name + "_iv", null) ?: return null
        val dataText = prefs.getString(name + "_data", null) ?: return null
        val iv = Base64.decode(ivText, Base64.NO_WRAP)
        val encrypted = Base64.decode(dataText, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, secretKey(), GCMParameterSpec(128, iv))
        return String(cipher.doFinal(encrypted), Charsets.UTF_8)
    }

    private fun deleteValue(name: String) {
        val prefs = getSharedPreferences(prefsName, Context.MODE_PRIVATE)
        prefs.edit()
            .remove(name + "_iv")
            .remove(name + "_data")
            .apply()
    }

    private fun biometricAvailable(): Boolean {
        val manager = BiometricManager.from(this)
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_WEAK or
            BiometricManager.Authenticators.DEVICE_CREDENTIAL
        return manager.canAuthenticate(authenticators) ==
            BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun authenticate(title: String, subtitle: String, result: MethodChannel.Result) {
        val executor = ContextCompat.getMainExecutor(this)
        var answered = false
        val prompt = BiometricPrompt(
            this,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    authResult: BiometricPrompt.AuthenticationResult
                ) {
                    if (!answered) {
                        answered = true
                        result.success(true)
                    }
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    if (!answered) {
                        answered = true
                        result.success(false)
                    }
                }
            }
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(title)
            .setSubtitle(subtitle)
            .setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_WEAK or
                    BiometricManager.Authenticators.DEVICE_CREDENTIAL
            )
            .build()
        prompt.authenticate(info)
    }
}
