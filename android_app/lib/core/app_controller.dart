/// Central app state. One controller owns settings, price, feature
/// config, embedded node data and the wallet gate. Screens read from
/// here and call actions here. The node runs inside the app and
/// starts by itself. There is no pairing step and nothing to type.
/// Money actions go through the embedded node after an explicit user
/// confirmation on a native screen. The feature host only supplies
/// signed layout config. It can never touch money, seed or node.
library;

import 'package:flutter/foundation.dart';

import '../services/embedded_node.dart';
import '../services/feature_host.dart';
import '../services/price_service.dart';
import '../services/secure_store.dart';
import '../services/stores.dart';

enum WalletGate { loading, setup, locked, ready }

class AppController extends ChangeNotifier {
  AppController({
    SettingsStore? settingsStore,
    LabelStore? labelStore,
    PriceService? priceService,
    FeatureHostClient? featureHost,
    SecureStore? secureStore,
    EmbeddedNode? node,
    this.gateRetryDelays = const [
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 8),
    ],
    this.gatePollDelay = const Duration(seconds: 3),
  })  : _settingsStore = settingsStore ?? SettingsStore(),
        _labelStore = labelStore ?? LabelStore(),
        _priceService = priceService ?? PriceService(),
        _featureHost = featureHost ?? FeatureHostClient(),
        secureStore = secureStore ?? SecureStore(),
        node = node ?? EmbeddedNode();

  final SettingsStore _settingsStore;
  final LabelStore _labelStore;
  final PriceService _priceService;
  final FeatureHostClient _featureHost;
  final SecureStore secureStore;

  /// The embedded node on this phone. Always present. It starts on
  /// its own in [start] and answers through the platform channel.
  final EmbeddedNode node;

  /// Waits between automatic node start retries. Injectable so
  /// tests prove recovery without real waiting.
  final List<Duration> gateRetryDelays;
  final Duration gatePollDelay;

  AppSettings settings = AppSettings();
  FeatureConfig features = FeatureConfig.fallback;
  BtcPrice? price;
  bool priceLoading = false;

  WalletGate gate = WalletGate.loading;
  String? gateMessage;
  bool nodeStarting = false;

  NodeInfo? nodeInfo;
  int? walletSats;
  int? channelSats;
  List<ChannelInfo> channels = [];
  List<PeerInfo> peers = [];
  List<ActivityItem> activityItems = [];
  bool nodeLoading = false;
  String? nodeError;
  bool watchtowerOn = false;
  bool backupReady = false;

  List<AddressLabel> labels = [];

  bool get nodeConnected => nodeInfo != null && nodeError == null;
  int? get totalSats {
    if (walletSats == null && channelSats == null) return null;
    return (walletSats ?? 0) + (channelSats ?? 0);
  }

  Future<void> start() async {
    settings = await _settingsStore.load();
    labels = await _labelStore.load();
    // Older builds stored a remote node credential. The embedded
    // node needs none, so any leftover copy is deleted at start.
    await secureStore.deleteSecret('node_macaroon');
    features = await _featureHost.loadCached(settings.installId);
    notifyListeners();
    refreshPrice();
    refreshFeatures();
    await resolveGate();
  }

  /// Starts the embedded node and lands on create, unlock or Home.
  ///
  /// Automatic recovery lives here. A slow first start keeps
  /// polling the wallet state instead of failing. A failed start
  /// retries with a short wait, because a previous daemon in the
  /// same app session may still be releasing its lock. Only after
  /// every attempt fails does the wallet stay locked, with the
  /// exact reason from the node, never a generic message.
  Future<void> resolveGate() async {
    if (nodeStarting) return;
    nodeStarting = true;
    notifyListeners();
    String? lastError;
    try {
      for (var attempt = 0; attempt < 4; attempt++) {
        try {
          var state = await node.startNode();
          // Slow phone. The daemon is alive and still starting.
          // Poll for up to three minutes before giving up, and
          // keep the person informed through gateMessage.
          var polls = 0;
          while ((state == 'WAITING_TO_START' || state.isEmpty) &&
              polls < 60) {
            gate = WalletGate.locked;
            gateMessage = 'Node is starting on this phone. '
                'First start can take a few minutes.';
            notifyListeners();
            await Future<void>.delayed(gatePollDelay);
            state = await node.walletState();
            polls++;
          }
          switch (state) {
            case 'NON_EXISTING':
              gate = WalletGate.setup;
              gateMessage = null;
            case 'LOCKED':
              gate = WalletGate.locked;
              gateMessage = null;
            case 'WAITING_TO_START':
            case '':
              gate = WalletGate.locked;
              gateMessage = 'Node is still starting on this phone '
                  'after three minutes. Keep ANT open and tap '
                  'Try starting the node again. Open diagnostics '
                  'if it stays like this.';
            default:
              gate = WalletGate.ready;
              gateMessage = null;
              refreshNode();
          }
          nodeStarting = false;
          notifyListeners();
          return;
        } on NodeException catch (error) {
          lastError = error.message;
        } catch (error) {
          lastError = 'Node start failed on this phone: $error';
        }
        if (attempt < 3) {
          gate = WalletGate.locked;
          gateMessage = 'Node did not start yet. Retrying. '
              'Reason: $lastError';
          notifyListeners();
          await Future<void>.delayed(
            attempt < gateRetryDelays.length
                ? gateRetryDelays[attempt]
                : Duration.zero,
          );
        }
      }
      gate = WalletGate.locked;
      gateMessage = lastError ??
          'Node could not start on this phone for an unknown reason. '
              'Open diagnostics and copy the report.';
    } finally {
      nodeStarting = false;
      notifyListeners();
    }
  }

  /// Makes sure the node is running before unlock, restarting it
  /// first when needed. Unlock must never report only that the
  /// node is not running. That generic message hid the real start
  /// failure on a real phone in version 1.3.0.
  Future<void> ensureNodeForUnlock() async {
    try {
      final state = await node.walletState();
      if (state == 'LOCKED' || state == 'NON_EXISTING') return;
      if (state == 'WAITING_TO_START' || state.isEmpty) {
        await resolveGate();
        if (gateMessage != null && gate != WalletGate.ready) {
          throw NodeException(gateMessage!);
        }
        return;
      }
      return;
    } on NodeException {
      // Not running. Fall through to a fresh start below, which
      // either recovers or surfaces the exact start reason.
    }
    await resolveGate();
    if (gateMessage != null && gate != WalletGate.ready) {
      throw NodeException(gateMessage!);
    }
  }

  /// Safe diagnostics text for the diagnostics screen and copy
  /// button. Secrets are scrubbed natively and again here.
  Future<String> diagnosticsText() async {
    Map<String, dynamic> diag;
    try {
      diag = await node.diagnostics();
    } on NodeException catch (error) {
      diag = {'diagnosticsError': error.message};
    } catch (error) {
      diag = {'diagnosticsError': '$error'};
    }
    final lines = <String>[
      'ANT Android diagnostics',
      'Gate: ${gate.name}',
      if (gateMessage != null) 'Gate message: $gateMessage',
    ];
    for (final entry in diag.entries) {
      if (entry.key == 'logLines') continue;
      lines.add('${entry.key}: ${entry.value}');
    }
    final logLines = diag['logLines'];
    if (logLines is List && logLines.isNotEmpty) {
      lines.add('');
      lines.add('Node log, secrets removed:');
      lines.addAll(logLines.map((line) => '$line'));
    }
    return scrubDiagnosticsText(lines.join('\n'));
  }

  Future<void> saveSettings() async {
    await _settingsStore.save(settings);
    notifyListeners();
  }

  Future<void> refreshPrice() async {
    priceLoading = true;
    notifyListeners();
    price = await _priceService.fetch();
    priceLoading = false;
    notifyListeners();
  }

  Future<bool> refreshFeatures() async {
    final fresh = await _featureHost.refresh(
      url: settings.featureHostUrl,
      installId: settings.installId,
      currentVersion: features.version,
    );
    if (fresh == null) return false;
    features = fresh;
    notifyListeners();
    return true;
  }

  Future<void> refreshNode() async {
    nodeLoading = true;
    notifyListeners();
    try {
      nodeInfo = await node.getInfo();
      walletSats = await node.walletBalanceSats();
      channelSats = await node.channelBalanceSats();
      channels = await node.channels();
      peers = await node.peers();
      activityItems = await node.activity();
      watchtowerOn = await node.watchtowerRegistered();
      backupReady = await node.channelBackupAvailable();
      nodeError = null;
    } on NodeException catch (error) {
      nodeError = error.message;
    } catch (_) {
      nodeError = 'The node on this phone did not answer. Try again.';
    }
    nodeLoading = false;
    notifyListeners();
  }

  Future<void> setLabel(String address, String label) async {
    labels = [
      for (final item in labels)
        if (item.address != address) item,
      AddressLabel(address: address, label: label),
    ];
    await _labelStore.save(labels);
    notifyListeners();
  }

  Future<void> removeLabel(String address) async {
    labels = labels.where((item) => item.address != address).toList();
    await _labelStore.save(labels);
    notifyListeners();
  }

  String? labelFor(String address) {
    for (final item in labels) {
      if (item.address == address) return item.label;
    }
    return null;
  }
}
