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
  /// A node that cannot start yet keeps the wallet locked with a
  /// plain message and a retry, never a setup form.
  Future<void> resolveGate() async {
    nodeStarting = true;
    notifyListeners();
    try {
      final state = await node.startNode();
      switch (state) {
        case 'NON_EXISTING':
          gate = WalletGate.setup;
        case 'LOCKED':
        case 'WAITING_TO_START':
          gate = WalletGate.locked;
        default:
          gate = WalletGate.ready;
          refreshNode();
      }
      gateMessage = null;
    } on NodeException catch (error) {
      gate = WalletGate.locked;
      gateMessage = error.message;
    } catch (_) {
      gate = WalletGate.locked;
      gateMessage = 'The node on this phone is still starting. '
          'Try again in a moment.';
    }
    nodeStarting = false;
    notifyListeners();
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
