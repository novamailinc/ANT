package store.novamail.ant

import android.content.Context
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.StatFs
import antmobile.Antmobile
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors
import org.json.JSONArray
import org.json.JSONObject

/**
 * Platform channel for the embedded ANT node.
 *
 * The node library runs inside this app process. Dart sends plain
 * wallet actions and receives plain maps. The node credential never
 * crosses this channel. It stays inside the Go library, which reads
 * it from private storage and attaches it to loopback requests.
 * Recovery words cross once, from genSeed to the secure backup
 * screen. The wallet password crosses from the unlock and create
 * screens into the Go library and is never stored here.
 *
 * Every call runs on one background thread, in order, because node
 * calls block while the daemon works.
 */
class EmbeddedNodeChannel(private val context: Context) {

    private val executor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    fun register(flutterEngine: FlutterEngine) {
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "store.novamail.ant/node"
        ).setMethodCallHandler { call, result ->
            executor.execute {
                try {
                    val value = dispatch(call)
                    mainHandler.post { result.success(value) }
                } catch (error: Throwable) {
                    // Throwable, not only Exception. A native library
                    // that cannot load on this phone architecture
                    // raises an Error, and the exact reason must
                    // reach the screen instead of a hung call.
                    val message = when (error) {
                        is UnsatisfiedLinkError ->
                            "The node library could not load on this phone. " +
                                "Architecture " +
                                Build.SUPPORTED_ABIS.joinToString(", ") +
                                ". Detail: " + (error.message ?: "link error")
                        else -> error.message?.takeIf { it.isNotBlank() }
                            ?: "The node on this phone could not do that. Try again."
                    }
                    mainHandler.post {
                        result.error("node_error", message, null)
                    }
                }
            }
        }
    }

    private fun dispatch(call: MethodCall): Map<String, Any?> {
        return when (call.method) {
            "startNode" -> {
                val dir = File(context.filesDir, "antnode")
                if (!dir.exists() && !dir.mkdirs()) {
                    throw IllegalStateException(
                        "Node data folder could not be created in private " +
                            "app storage. Check free storage on this phone."
                    )
                }
                val freeBytes = StatFs(context.filesDir.absolutePath).availableBytes
                if (freeBytes < 50L * 1024 * 1024) {
                    throw IllegalStateException(
                        "Not enough free storage for the node on this phone. " +
                            "Free space is " + (freeBytes / (1024 * 1024)) +
                            " MB, the node needs at least 50 MB free."
                    )
                }
                val status = parse(
                    Antmobile.start(dir.absolutePath, BuildConfig.ANT_NEUTRINO_PEER)
                )
                mapOf(
                    "state" to (status["walletState"] ?: "UNKNOWN"),
                    "lastStartError" to (status["lastStartError"] ?: ""),
                    "startAttempts" to (status["startAttempts"] ?: 0)
                )
            }
            "diagnostics" -> {
                val diag = parse(Antmobile.diagnostics()).toMutableMap()
                diag["androidVersion"] = Build.VERSION.RELEASE ?: ""
                diag["androidSdk"] = Build.VERSION.SDK_INT
                diag["deviceModel"] = Build.MODEL ?: ""
                diag["abis"] = Build.SUPPORTED_ABIS.toList()
                diag["freeBytes"] =
                    StatFs(context.filesDir.absolutePath).availableBytes
                diag["appVersion"] = try {
                    context.packageManager
                        .getPackageInfo(context.packageName, 0).versionName ?: ""
                } catch (error: Exception) {
                    ""
                }
                diag
            }
            "stopNode" -> {
                Antmobile.stop()
                mapOf("state" to "STOPPED")
            }
            "walletState" -> parse(Antmobile.walletState())
            "genSeed" -> {
                val seed = parse(Antmobile.genSeed())
                mapOf("words" to (seed["cipher_seed_mnemonic"] ?: emptyList<String>()))
            }
            "initWallet" -> {
                val password = call.argument<String>("password") ?: ""
                val words = call.argument<List<String>>("words") ?: emptyList()
                parse(Antmobile.initWallet(password, JSONArray(words).toString()))
            }
            "unlockWallet" -> {
                val password = call.argument<String>("password") ?: ""
                parse(Antmobile.unlockWallet(password))
            }
            "getInfo" -> parse(Antmobile.getInfo())
            "walletBalance" -> parse(Antmobile.walletBalance())
            "channelBalance" -> parse(Antmobile.channelBalance())
            "peers" -> parse(Antmobile.listPeers())
            "connectPeer" -> parse(
                Antmobile.connectPeer(
                    call.argument<String>("pubkey") ?: "",
                    call.argument<String>("host") ?: ""
                )
            )
            "channels" -> parse(Antmobile.listChannels())
            "openChannel" -> parse(
                Antmobile.openChannel(
                    call.argument<String>("pubkey") ?: "",
                    (call.argument<Number>("amountSats") ?: 0).toLong()
                )
            )
            "closeChannel" -> parse(
                Antmobile.closeChannel(
                    call.argument<String>("fundingTxid") ?: "",
                    (call.argument<Number>("outputIndex") ?: 0).toLong(),
                    call.argument<Boolean>("force") ?: false
                )
            )
            "newAddress" -> parse(Antmobile.newAddress())
            "addInvoice" -> parse(
                Antmobile.addInvoice(
                    (call.argument<Number>("amountSats") ?: 0).toLong(),
                    call.argument<String>("memo") ?: ""
                )
            )
            "decodeInvoice" -> parse(
                Antmobile.decodeInvoice(call.argument<String>("invoice") ?: "")
            )
            "payInvoice" -> {
                val body = parse(
                    Antmobile.payInvoice(
                        call.argument<String>("invoice") ?: "",
                        (call.argument<Number>("feeLimitSats") ?: 100).toLong()
                    )
                )
                val result = (body["result"] as? Map<*, *>) ?: body
                val status = result["status"]?.toString() ?: ""
                if (status.isNotEmpty() && status != "SUCCEEDED") {
                    val reason = result["failure_reason"]?.toString() ?: ""
                    throw IllegalStateException(
                        if (reason.isEmpty()) {
                            "The payment did not go through. No money moved."
                        } else {
                            "The payment did not go through. $reason. No money moved."
                        }
                    )
                }
                body
            }
            "sendCoins" -> parse(
                Antmobile.sendCoins(
                    call.argument<String>("address") ?: "",
                    (call.argument<Number>("amountSats") ?: 0).toLong()
                )
            )
            "estimateFee" -> parse(
                Antmobile.estimateFee(
                    call.argument<String>("address") ?: "",
                    (call.argument<Number>("amountSats") ?: 0).toLong()
                )
            )
            "activity" -> parse(Antmobile.activity())
            "watchtower" -> parse(Antmobile.watchtower())
            "channelBackup" -> parse(Antmobile.channelBackup())
            "nodeLogs" -> parse(
                Antmobile.nodeLogs(
                    (call.argument<Number>("maxLines") ?: 120).toLong()
                )
            )
            else -> throw IllegalStateException("Unknown node action.")
        }
    }

    private fun parse(json: String): Map<String, Any?> {
        if (json.isBlank()) return emptyMap()
        return toMap(JSONObject(json))
    }

    private fun toMap(obj: JSONObject): Map<String, Any?> {
        val map = mutableMapOf<String, Any?>()
        val keys = obj.keys()
        while (keys.hasNext()) {
            val key = keys.next()
            map[key] = convert(obj.get(key))
        }
        return map
    }

    private fun convert(value: Any?): Any? {
        return when (value) {
            JSONObject.NULL -> null
            is JSONObject -> toMap(value)
            is JSONArray -> List(value.length()) { index -> convert(value.get(index)) }
            else -> value
        }
    }
}
