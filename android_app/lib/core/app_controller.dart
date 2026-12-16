/// Central app state. One controller owns settings, price, feature
/// config, node data and the wallet gate. Screens read from here and
/// call actions here. Money actions always go through the node client
/// after an explicit user confirmation on a native screen.
library;

import 'package:flutter/foundation.dart';

import '../services/feature_host.dart';
import '../services/node_client.dart';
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
  })  : _settingsStore = settingsStore ?? SettingsStore(),
        _labelStore = labelStore ?? LabelStore(),
        _priceService = priceService ?? PriceService(),
        _featureHost = featureHost ?? FeatureHostClient(),
        secureStore = secureStore ?? SecureStore();

  final SettingsStore _settingsStore;
  final LabelStore _labelStore;
  final PriceService _priceService;
  final FeatureHostClient _featureHost;
  final SecureStore secureStore;

  AppSettings settings = AppSettings();
  FeatureConfig features = FeatureConfig.fallback;
  BtcPrice? price;
  bool priceLoading = false;

  WalletGate gate = WalletGate.loading;
  String? gateMessage;
  bool offlineMode = false;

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
  String? _macaroonHex;

  bool get hasNode => settings.hasNode;
  bool get nodeConnected => nodeInfo != null && nodeError == null;
  int? get totalSats {
    if (walletSats == null && channelSats == null) return null;
    return (walletSats ?? 0) + (channelSats ?? 0);
  }

  NodeClient? get node {
    if (!hasNode) return null;
    return NodeClient(
      baseUrl: settings.nodeUrl.replaceAll(RegExp(r'/$'), ''),
      macaroonHex: _macaroonHex,
      trustCertificate: settings.trustNodeCertificate,
    );
  }

  Future<void> start() async {
    settings = await _settingsStore.load();
    labels = await _labelStore.load();
    _macaroonHex = await secureStore.readSecret('node_macaroon');
    features = await _featureHost.loadCached(settings.installId);
    notifyListeners();
    refreshPrice();
    refreshFeatures();
    await resolveGate();
  }

  Future<void> resolveGate() async {
    if (!hasNode) {
      gate = WalletGate.setup;
      gateMessage = null;
      notifyListeners();
      return;
    }
    try {
      final state = await node!.walletState();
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
    }
    notifyListeners();
  }

  void enterOffline() {
    offlineMode = true;
    gate = WalletGate.ready;
    notifyListeners();
  }

  Future<void> saveSettings() async {
    await _settingsStore.save(settings);
    notifyListeners();
  }

  Future<void> saveMacaroon(String hex) async {
    final clean = hex.trim().toLowerCase();
    if (clean.isEmpty) {
      _macaroonHex = null;
      await secureStore.deleteSecret('node_macaroon');
    } else {
      _macaroonHex = clean;
      await secureStore.storeSecret('node_macaroon', clean);
    }
    notifyListeners();
  }

  bool get hasMacaroon => _macaroonHex != null && _macaroonHex!.isNotEmpty;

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
    final client = node;
    if (client == null) return;
    nodeLoading = true;
    notifyListeners();
    try {
      nodeInfo = await client.getInfo();
      walletSats = await client.walletBalanceSats();
      channelSats = await client.channelBalanceSats();
      channels = await client.channels();
      peers = await client.peers();
      activityItems = await client.activity();
      watchtowerOn = await client.watchtowerRegistered();
      backupReady = await client.channelBackupAvailable();
      nodeError = null;
      offlineMode = false;
    } on NodeException catch (error) {
      nodeError = error.message;
    } catch (_) {
      nodeError = 'Could not reach your node. Try again.';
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
