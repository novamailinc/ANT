/// Embedded ANT node client.
///
/// The node runs inside this app on the phone. There is no pairing,
/// no address to type and no credential to paste, anywhere in the
/// app. Dart talks to the native side over one platform channel and
/// the native side owns the node process, its data folder and its
/// credentials. Nothing secret ever crosses back into Dart except
/// the recovery words at wallet creation, shown once on a secure
/// screen, and the wallet password the user types goes straight to
/// the native side and is never stored by Dart.
///
/// Platform channel contract, implemented by the native side:
///
/// Channel: store.novamail.ant/node
///
/// Methods and replies. Replies are maps. Camel case keys are the
/// contract; snake case spellings from the node RPC are also
/// accepted so the native side may pass node fields through.
///
/// startNode {} -> {state}
///   Starts the embedded node if it is not running. Safe to call
///   again. State is one of NON_EXISTING, LOCKED, WAITING_TO_START,
///   UNLOCKED, RPC_ACTIVE, SERVER_ACTIVE.
/// stopNode {} -> {state}
///   Stops the embedded node gracefully. Starting again in the same
///   app session must recover, which the emulator proof exercises.
/// walletState {} -> {state}
/// genSeed {} -> {words: [24 words]}
/// initWallet {password, words} -> {}
/// unlockWallet {password} -> {}
/// getInfo {} -> {identityPubkey, alias, blockHeight, syncedToChain,
///   numPeers, numActiveChannels, chains: [..], syncProgress (0..1,
///   optional), batteryPercent (optional), dataBytes (optional)}
/// walletBalance {} -> {sats}
/// channelBalance {} -> {sats}
/// peers {} -> {peers: [{pubkey, address}]}
/// connectPeer {pubkey, host} -> {}
/// channels {} -> {channels: [{remotePubkey, channelPoint,
///   capacitySats, localSats, remoteSats, active}]}
/// openChannel {pubkey, amountSats} -> {txid}
/// closeChannel {fundingTxid, outputIndex, force} -> {}
/// newAddress {} -> {address}
/// addInvoice {amountSats, memo} -> {paymentRequest}
/// decodeInvoice {invoice} -> node decode map, passed through
/// payInvoice {invoice, feeLimitSats} -> {}
/// sendCoins {address, amountSats} -> {txid}
/// estimateFee {address, amountSats} -> {feeSats}
/// activity {} -> {items: [{title, amountSats, timeMs, status,
///   isChannelEvent}]}
/// watchtower {} -> {registered}
/// channelBackup {} -> {available}
/// diagnostics {} -> safe startup diagnostics map, secrets already
///   scrubbed by the native side. Works after a failed start.
/// nodeLogs {maxLines} -> {lines: [..]}  Advanced screen only.
///   Lines must already be scrubbed by the native side. Dart never
///   logs them anywhere else.
///
/// Errors come back as PlatformException with a plain message safe
/// to show the user. Error text must never contain seed words,
/// passwords or credentials.
library;

import 'package:flutter/services.dart';

class NodeException implements Exception {
  NodeException(this.message, {this.code});
  final String message;
  final String? code;

  @override
  String toString() => message;
}

class NodeInfo {
  const NodeInfo({
    required this.identityPubkey,
    required this.alias,
    required this.blockHeight,
    required this.syncedToChain,
    required this.numPeers,
    required this.numActiveChannels,
    required this.chains,
    this.syncProgress,
    this.batteryPercent,
    this.dataBytes,
  });

  final String identityPubkey;
  final String alias;
  final int blockHeight;
  final bool syncedToChain;
  final int numPeers;
  final int numActiveChannels;
  final List<String> chains;

  /// 0..1 when the native side can measure it, null when unknown.
  final double? syncProgress;

  /// Phone battery percent when the native side reports it.
  final int? batteryPercent;

  /// Bytes the embedded node data uses on this phone, when known.
  final int? dataBytes;

  bool get isMainnet => chains.any((chain) => chain.contains('mainnet'));
}

class ChannelInfo {
  const ChannelInfo({
    required this.remotePubkey,
    required this.channelPoint,
    required this.capacitySats,
    required this.localSats,
    required this.remoteSats,
    required this.active,
  });

  final String remotePubkey;
  final String channelPoint;
  final int capacitySats;
  final int localSats;
  final int remoteSats;
  final bool active;

  String get fundingTxid => channelPoint.split(':').first;
  int get outputIndex => int.tryParse(channelPoint.split(':').last) ?? 0;
}

class PeerInfo {
  const PeerInfo({required this.pubkey, required this.address});
  final String pubkey;
  final String address;
}

class ActivityItem {
  const ActivityItem({
    required this.title,
    required this.amountSats,
    required this.time,
    required this.status,
    required this.isChannelEvent,
  });

  final String title;
  final int amountSats;
  final DateTime time;
  final String status;
  final bool isChannelEvent;
}

int _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

int? _asIntOrNull(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toInt();
  return int.tryParse('$value');
}

double? _asDoubleOrNull(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse('$value');
}

class EmbeddedNode {
  EmbeddedNode({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(channelName);

  static const String channelName = 'store.novamail.ant/node';

  final MethodChannel _channel;

  Future<Map<String, dynamic>> _call(
    String method, [
    Map<String, dynamic>? arguments,
  ]) async {
    try {
      final result = await _channel.invokeMethod<dynamic>(method, arguments);
      if (result == null) return {};
      if (result is Map) {
        return result.map((key, value) => MapEntry('$key', value));
      }
      return {'value': result};
    } on MissingPluginException {
      throw NodeException(
        'The embedded node is not available in this build yet. '
        'Your wallet and words are safe on this phone.',
        code: 'node_unavailable',
      );
    } on PlatformException catch (error) {
      final message = error.message?.trim();
      throw NodeException(
        message == null || message.isEmpty
            ? 'The node on this phone could not do that. Try again.'
            : message,
        code: error.code,
      );
    }
  }

  dynamic _pick(Map<String, dynamic> data, List<String> keys) {
    for (final key in keys) {
      if (data.containsKey(key) && data[key] != null) return data[key];
    }
    return null;
  }

  /// Starts the embedded node. Safe to call on every app start.
  /// Returns the wallet state once the node answers.
  Future<String> startNode() async {
    final data = await _call('startNode');
    final state = '${_pick(data, ['state']) ?? ''}';
    return state.isEmpty ? walletState() : state;
  }

  /// Stops the embedded node gracefully and waits for it to finish
  /// writing its databases. The next start in the same app session
  /// recovers through the normal gate path.
  Future<void> stopNode() async {
    await _call('stopNode');
  }

  Future<String> walletState() async {
    final data = await _call('walletState');
    return '${_pick(data, ['state']) ?? 'UNKNOWN'}';
  }

  Future<List<String>> genSeed() async {
    final data = await _call('genSeed');
    final raw = _pick(data, ['words', 'cipher_seed_mnemonic']);
    final words = (raw as List<dynamic>? ?? []).map((word) => '$word').toList();
    if (words.length != 24) {
      throw NodeException('The node did not return recovery words.');
    }
    return words;
  }

  Future<void> initWallet(String password, List<String> words) async {
    await _call('initWallet', {'password': password, 'words': words});
  }

  Future<void> unlockWallet(String password) async {
    await _call('unlockWallet', {'password': password});
  }

  Future<NodeInfo> getInfo() async {
    final data = await _call('getInfo');
    final chains = (_pick(data, ['chains']) as List<dynamic>? ?? [])
        .map((chain) => chain is Map
            ? '${chain['network'] ?? chain['chain'] ?? ''}'
            : '$chain')
        .toList();
    return NodeInfo(
      identityPubkey:
          '${_pick(data, ['identityPubkey', 'identity_pubkey']) ?? ''}',
      alias: '${_pick(data, ['alias']) ?? ''}',
      blockHeight: _asInt(_pick(data, ['blockHeight', 'block_height'])),
      syncedToChain: _pick(data, ['syncedToChain', 'synced_to_chain']) == true,
      numPeers: _asInt(_pick(data, ['numPeers', 'num_peers'])),
      numActiveChannels:
          _asInt(_pick(data, ['numActiveChannels', 'num_active_channels'])),
      chains: chains,
      syncProgress:
          _asDoubleOrNull(_pick(data, ['syncProgress', 'sync_progress'])),
      batteryPercent:
          _asIntOrNull(_pick(data, ['batteryPercent', 'battery_percent'])),
      dataBytes: _asIntOrNull(_pick(data, ['dataBytes', 'data_bytes'])),
    );
  }

  Future<int> walletBalanceSats() async {
    final data = await _call('walletBalance');
    return _asInt(_pick(data, ['sats', 'total_balance', 'totalBalance']));
  }

  Future<int> channelBalanceSats() async {
    final data = await _call('channelBalance');
    final local = _pick(data, ['local_balance', 'localBalance']);
    if (local is Map) return _asInt(local['sat']);
    return _asInt(_pick(data, ['sats', 'balance']));
  }

  Future<List<PeerInfo>> peers() async {
    final data = await _call('peers');
    return (_pick(data, ['peers']) as List<dynamic>? ?? []).map((raw) {
      final peer = raw as Map;
      return PeerInfo(
        pubkey: '${peer['pubkey'] ?? peer['pub_key'] ?? ''}',
        address: '${peer['address'] ?? ''}',
      );
    }).toList();
  }

  Future<void> connectPeer(String pubkey, String host) async {
    await _call('connectPeer', {'pubkey': pubkey, 'host': host});
  }

  Future<List<ChannelInfo>> channels() async {
    final data = await _call('channels');
    return (_pick(data, ['channels']) as List<dynamic>? ?? []).map((raw) {
      final channel = raw as Map;
      return ChannelInfo(
        remotePubkey:
            '${channel['remotePubkey'] ?? channel['remote_pubkey'] ?? ''}',
        channelPoint:
            '${channel['channelPoint'] ?? channel['channel_point'] ?? ''}',
        capacitySats: _asInt(channel['capacitySats'] ?? channel['capacity']),
        localSats: _asInt(channel['localSats'] ?? channel['local_balance']),
        remoteSats: _asInt(channel['remoteSats'] ?? channel['remote_balance']),
        active: channel['active'] == true,
      );
    }).toList();
  }

  Future<String> openChannel(String pubkey, int amountSats) async {
    final data = await _call('openChannel', {
      'pubkey': pubkey,
      'amountSats': amountSats,
    });
    return '${_pick(data, ['txid', 'funding_txid_str']) ?? ''}';
  }

  Future<void> closeChannel(ChannelInfo channel, {bool force = false}) async {
    await _call('closeChannel', {
      'fundingTxid': channel.fundingTxid,
      'outputIndex': channel.outputIndex,
      'force': force,
    });
  }

  Future<String> newAddress() async {
    final data = await _call('newAddress');
    final address = '${_pick(data, ['address']) ?? ''}';
    if (address.isEmpty) {
      throw NodeException('The node did not return an address.');
    }
    return address;
  }

  Future<String> addInvoice(int amountSats, String memo) async {
    final data = await _call('addInvoice', {
      'amountSats': amountSats,
      'memo': memo,
    });
    final request =
        '${_pick(data, ['paymentRequest', 'payment_request']) ?? ''}';
    if (request.isEmpty) {
      throw NodeException('The node did not return a payment request.');
    }
    return request;
  }

  Future<Map<String, dynamic>> decodeInvoice(String invoice) async {
    return _call('decodeInvoice', {'invoice': invoice});
  }

  Future<void> payInvoice(String invoice, {int feeLimitSats = 100}) async {
    await _call('payInvoice', {
      'invoice': invoice,
      'feeLimitSats': feeLimitSats,
    });
  }

  Future<String> sendCoins(String address, int amountSats) async {
    final data = await _call('sendCoins', {
      'address': address,
      'amountSats': amountSats,
    });
    return '${_pick(data, ['txid']) ?? ''}';
  }

  Future<int?> estimateFeeSats(String address, int amountSats) async {
    try {
      final data = await _call('estimateFee', {
        'address': address,
        'amountSats': amountSats,
      });
      final fee = _asInt(_pick(data, ['feeSats', 'fee_sat']));
      return fee > 0 ? fee : null;
    } catch (_) {
      return null;
    }
  }

  Future<List<ActivityItem>> activity() async {
    final data = await _call('activity');
    final items = (_pick(data, ['items']) as List<dynamic>? ?? []).map((raw) {
      final item = raw as Map;
      final timeMs = _asInt(item['timeMs'] ?? item['time_ms']);
      return ActivityItem(
        title: '${item['title'] ?? 'Bitcoin'}',
        amountSats: _asInt(item['amountSats'] ?? item['amount_sats']),
        time: DateTime.fromMillisecondsSinceEpoch(timeMs),
        status: '${item['status'] ?? ''}',
        isChannelEvent: item['isChannelEvent'] == true,
      );
    }).toList();
    items.sort((a, b) => b.time.compareTo(a.time));
    return items;
  }

  Future<bool> watchtowerRegistered() async {
    try {
      final data = await _call('watchtower');
      return _pick(data, ['registered']) == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> channelBackupAvailable() async {
    try {
      final data = await _call('channelBackup');
      return _pick(data, ['available']) == true;
    } catch (_) {
      return false;
    }
  }

  /// Safe startup diagnostics. Exact last start error, attempt
  /// count, device facts and scrubbed log lines. Works even when
  /// the node failed to start, which is when it matters most.
  Future<Map<String, dynamic>> diagnostics() async {
    return _call('diagnostics');
  }

  /// Recent node log lines for the Advanced screen only. The native
  /// side scrubs secrets before returning them.
  Future<List<String>> nodeLogs({int maxLines = 120}) async {
    final data = await _call('nodeLogs', {'maxLines': maxLines});
    return (_pick(data, ['lines']) as List<dynamic>? ?? [])
        .map((line) => '$line')
        .toList();
  }
}

/// Last line of defence before diagnostics text is shown or copied.
/// The native side already scrubs. This removes credential shaped
/// values again on the Dart side, so a future native change cannot
/// leak a secret into a copied report.
String scrubDiagnosticsText(String text) {
  var result = text.replaceAll(
    RegExp(r'[0-9a-fA-F]{40,}'),
    '[redacted]',
  );
  result = result.replaceAll(
    RegExp(r'[A-Za-z0-9+/=_-]{48,}'),
    '[redacted]',
  );
  final lines = result.split('\n').where((line) {
    final lower = line.toLowerCase();
    return !lower.contains('macaroon') &&
        !lower.contains('mnemonic') &&
        !lower.contains('wallet_password');
  });
  return lines.join('\n');
}
