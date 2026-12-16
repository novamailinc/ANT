/// Client for the ANT node REST API, the same routes the desktop app
/// uses. The phone talks to a node the user controls, over an encrypted
/// link, with the admin macaroon held in the Keystore backed store.
/// The macaroon is never logged and never leaves the phone except as
/// the auth header to the user own node.
library;

import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

class NodeException implements Exception {
  NodeException(this.message, {this.statusCode});
  final String message;
  final int? statusCode;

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
  });

  final String identityPubkey;
  final String alias;
  final int blockHeight;
  final bool syncedToChain;
  final int numPeers;
  final int numActiveChannels;
  final List<String> chains;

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

class NodeClient {
  NodeClient({
    required this.baseUrl,
    required this.macaroonHex,
    required this.trustCertificate,
  });

  final String baseUrl;
  final String? macaroonHex;

  /// ANT nodes serve a self signed certificate. When the user turns
  /// this on for their own node, the app accepts that certificate.
  /// The setting screen explains the risk in plain words.
  final bool trustCertificate;

  http.Client _buildClient() {
    final inner = HttpClient();
    if (trustCertificate) {
      final host = Uri.parse(baseUrl).host;
      inner.badCertificateCallback = (cert, certHost, port) => certHost == host;
    }
    inner.connectionTimeout = const Duration(seconds: 15);
    return IOClient(inner);
  }

  Future<dynamic> _request(
    String method,
    String route, {
    Map<String, dynamic>? body,
    bool withMacaroon = true,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final client = _buildClient();
    try {
      final uri = Uri.parse('$baseUrl$route');
      final headers = <String, String>{'Content-Type': 'application/json'};
      if (withMacaroon && macaroonHex != null && macaroonHex!.isNotEmpty) {
        headers['Grpc-Metadata-macaroon'] = macaroonHex!;
      }
      final payload = body == null ? null : jsonEncode(body);
      late http.Response response;
      switch (method) {
        case 'GET':
          response = await client.get(uri, headers: headers).timeout(timeout);
        case 'POST':
          response = await client
              .post(uri, headers: headers, body: payload)
              .timeout(timeout);
        case 'DELETE':
          response =
              await client.delete(uri, headers: headers).timeout(timeout);
        default:
          throw NodeException('Unsupported request.');
      }
      dynamic data;
      try {
        data = response.body.isEmpty ? {} : jsonDecode(response.body);
      } catch (_) {
        // Streaming routes answer with one JSON object per line.
        final lines =
            response.body.split('\n').where((line) => line.trim().isNotEmpty);
        data = lines.isEmpty ? {} : jsonDecode(lines.last);
        if (data is Map && data.containsKey('result')) data = data['result'];
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return data;
      }
      final message = data is Map
          ? '${data['message'] ?? data['error'] ?? 'The node refused the request.'}'
          : 'The node refused the request.';
      throw NodeException(message, statusCode: response.statusCode);
    } on NodeException {
      rethrow;
    } on SocketException {
      throw NodeException(
        'Could not reach your node. Check the address and that the node is running.',
      );
    } on HandshakeException {
      throw NodeException(
        'The node certificate was not trusted. Review the node connection settings.',
      );
    } catch (error) {
      if (error.toString().contains('TimeoutException')) {
        throw NodeException('Your node did not answer in time. Try again.');
      }
      throw NodeException('Could not reach your node. Try again.');
    } finally {
      client.close();
    }
  }

  /// Wallet state before unlock. One of NON_EXISTING, LOCKED,
  /// UNLOCKED, RPC_ACTIVE, SERVER_ACTIVE, WAITING_TO_START.
  Future<String> walletState() async {
    final data = await _request(
      'GET',
      '/v1/state',
      withMacaroon: false,
      timeout: const Duration(seconds: 10),
    ) as Map<String, dynamic>;
    return '${data['state'] ?? 'UNKNOWN'}';
  }

  Future<List<String>> genSeed() async {
    final data = await _request('GET', '/v1/genseed', withMacaroon: false)
        as Map<String, dynamic>;
    final words = (data['cipher_seed_mnemonic'] as List<dynamic>? ?? [])
        .map((word) => '$word')
        .toList();
    if (words.length != 24) {
      throw NodeException('The node did not return recovery words.');
    }
    return words;
  }

  Future<void> initWallet(String password, List<String> words) async {
    await _request(
      'POST',
      '/v1/initwallet',
      withMacaroon: false,
      timeout: const Duration(seconds: 120),
      body: {
        'wallet_password': base64Encode(utf8.encode(password)),
        'cipher_seed_mnemonic': words,
        'stateless_init': false,
      },
    );
  }

  Future<void> unlockWallet(String password) async {
    await _request(
      'POST',
      '/v1/unlockwallet',
      withMacaroon: false,
      timeout: const Duration(seconds: 120),
      body: {'wallet_password': base64Encode(utf8.encode(password))},
    );
  }

  Future<NodeInfo> getInfo() async {
    final data = await _request('GET', '/v1/getinfo') as Map<String, dynamic>;
    final chains = (data['chains'] as List<dynamic>? ?? [])
        .map((chain) => chain is Map ? '${chain['network'] ?? ''}' : '$chain')
        .toList();
    return NodeInfo(
      identityPubkey: '${data['identity_pubkey'] ?? ''}',
      alias: '${data['alias'] ?? ''}',
      blockHeight: _asInt(data['block_height']),
      syncedToChain: data['synced_to_chain'] == true,
      numPeers: _asInt(data['num_peers']),
      numActiveChannels: _asInt(data['num_active_channels']),
      chains: chains,
    );
  }

  Future<int> walletBalanceSats() async {
    final data = await _request('GET', '/v1/balance/blockchain')
        as Map<String, dynamic>;
    return _asInt(data['total_balance']);
  }

  Future<int> channelBalanceSats() async {
    final data =
        await _request('GET', '/v1/balance/channels') as Map<String, dynamic>;
    final local = data['local_balance'];
    if (local is Map) return _asInt(local['sat']);
    return _asInt(data['balance']);
  }

  Future<List<PeerInfo>> peers() async {
    final data = await _request('GET', '/v1/peers') as Map<String, dynamic>;
    return (data['peers'] as List<dynamic>? ?? [])
        .map(
          (peer) => PeerInfo(
            pubkey: '${(peer as Map)['pub_key'] ?? ''}',
            address: '${peer['address'] ?? ''}',
          ),
        )
        .toList();
  }

  Future<void> connectPeer(String pubkey, String host) async {
    await _request('POST', '/v1/peers', body: {
      'addr': {'pubkey': pubkey, 'host': host},
      'perm': true,
      'timeout': '30',
    });
  }

  Future<List<ChannelInfo>> channels() async {
    final data = await _request('GET', '/v1/channels') as Map<String, dynamic>;
    return (data['channels'] as List<dynamic>? ?? []).map((raw) {
      final channel = raw as Map;
      return ChannelInfo(
        remotePubkey: '${channel['remote_pubkey'] ?? ''}',
        channelPoint: '${channel['channel_point'] ?? ''}',
        capacitySats: _asInt(channel['capacity']),
        localSats: _asInt(channel['local_balance']),
        remoteSats: _asInt(channel['remote_balance']),
        active: channel['active'] == true,
      );
    }).toList();
  }

  Future<String> openChannel(String pubkey, int amountSats) async {
    final data = await _request(
      'POST',
      '/v1/channels',
      timeout: const Duration(seconds: 180),
      body: {
        'node_pubkey_string': pubkey,
        'local_funding_amount': '$amountSats',
        'push_sat': '0',
        'private': false,
      },
    ) as Map<String, dynamic>;
    final txid = data['funding_txid_str'] ?? data['funding_txid_bytes'];
    return '${txid ?? ''}';
  }

  Future<void> closeChannel(ChannelInfo channel, {bool force = false}) async {
    await _request(
      'DELETE',
      '/v1/channels/${channel.fundingTxid}/${channel.outputIndex}'
      '?force=$force',
      timeout: const Duration(seconds: 180),
    );
  }

  Future<String> newAddress() async {
    final data = await _request(
      'GET',
      '/v1/newaddress?type=WITNESS_PUBKEY_HASH',
    ) as Map<String, dynamic>;
    final address = '${data['address'] ?? ''}';
    if (address.isEmpty) {
      throw NodeException('The node did not return an address.');
    }
    return address;
  }

  Future<String> addInvoice(int amountSats, String memo) async {
    final data = await _request(
      'POST',
      '/v1/invoices',
      timeout: const Duration(seconds: 120),
      body: {
        'value': '$amountSats',
        'memo': memo,
        'expiry': '3600',
        'private': false,
      },
    ) as Map<String, dynamic>;
    final request = '${data['payment_request'] ?? ''}';
    if (request.isEmpty) {
      throw NodeException('The node did not return a payment request.');
    }
    return request;
  }

  Future<Map<String, dynamic>> decodeInvoice(String invoice) async {
    return await _request(
      'GET',
      '/v1/payreq/${Uri.encodeComponent(invoice)}',
    ) as Map<String, dynamic>;
  }

  Future<void> payInvoice(String invoice, {int feeLimitSats = 100}) async {
    final data = await _request(
      'POST',
      '/v2/router/send',
      timeout: const Duration(seconds: 90),
      body: {
        'payment_request': invoice,
        'timeout_seconds': 60,
        'fee_limit_sat': '$feeLimitSats',
        'allow_self_payment': false,
        'no_inflight_updates': true,
      },
    );
    final result = data is Map && data['result'] is Map ? data['result'] : data;
    final status = result is Map ? '${result['status'] ?? ''}' : '';
    if (status.isNotEmpty && status != 'SUCCEEDED') {
      final reason = result is Map ? '${result['failure_reason'] ?? ''}' : '';
      throw NodeException(
        reason.isEmpty
            ? 'The payment did not go through. No money moved.'
            : 'The payment did not go through. $reason. No money moved.',
      );
    }
  }

  Future<String> sendCoins(String address, int amountSats) async {
    final data = await _request(
      'POST',
      '/v1/transactions',
      timeout: const Duration(seconds: 120),
      body: {'addr': address, 'amount': '$amountSats', 'send_all': false},
    ) as Map<String, dynamic>;
    return '${data['txid'] ?? ''}';
  }

  Future<int?> estimateFeeSats(String address, int amountSats) async {
    try {
      final data = await _request(
        'POST',
        '/v1/transactions/fee',
        body: {'addr': address, 'amount': '$amountSats'},
      ) as Map<String, dynamic>;
      final fee = _asInt(data['fee_sat']);
      return fee > 0 ? fee : null;
    } catch (_) {
      return null;
    }
  }

  /// Merged payments, invoices and chain transactions, newest first.
  Future<List<ActivityItem>> activity() async {
    final items = <ActivityItem>[];

    final transactions = await _request('GET', '/v1/transactions')
        as Map<String, dynamic>;
    for (final raw in transactions['transactions'] as List<dynamic>? ?? []) {
      final tx = raw as Map;
      final amount = _asInt(tx['amount']);
      final confirmations = _asInt(tx['num_confirmations']);
      items.add(
        ActivityItem(
          title: amount >= 0 ? 'Received' : 'Sent',
          amountSats: amount,
          time: DateTime.fromMillisecondsSinceEpoch(
            _asInt(tx['time_stamp']) * 1000,
          ),
          status: confirmations > 0 ? 'Confirmed' : 'Pending',
          isChannelEvent: false,
        ),
      );
    }

    try {
      final payments = await _request(
        'GET',
        '/v1/payments?include_incomplete=true&max_payments=100&reversed=true',
      ) as Map<String, dynamic>;
      for (final raw in payments['payments'] as List<dynamic>? ?? []) {
        final payment = raw as Map;
        if ('${payment['status']}' != 'SUCCEEDED') continue;
        items.add(
          ActivityItem(
            title: 'Sent',
            amountSats: -_asInt(payment['value_sat'] ?? payment['value']),
            time: DateTime.fromMillisecondsSinceEpoch(
              _asInt(payment['creation_time_ns']) ~/ 1000000,
            ),
            status: 'Instant',
            isChannelEvent: false,
          ),
        );
      }
    } catch (_) {
      // Chain activity still shows when payment history is unavailable.
    }

    try {
      final invoices = await _request(
        'GET',
        '/v1/invoices?num_max_invoices=100&reversed=true',
      ) as Map<String, dynamic>;
      for (final raw in invoices['invoices'] as List<dynamic>? ?? []) {
        final invoice = raw as Map;
        if (invoice['settled'] != true) continue;
        items.add(
          ActivityItem(
            title: 'Received',
            amountSats: _asInt(invoice['amt_paid_sat'] ?? invoice['value']),
            time: DateTime.fromMillisecondsSinceEpoch(
              _asInt(invoice['settle_date']) * 1000,
            ),
            status: 'Instant',
            isChannelEvent: false,
          ),
        );
      }
    } catch (_) {
      // Same as above. Partial history beats an error screen.
    }

    items.sort((a, b) => b.time.compareTo(a.time));
    return items;
  }

  Future<bool> watchtowerRegistered() async {
    try {
      final data = await _request('GET', '/v2/watchtower/client')
          as Map<String, dynamic>;
      final towers = data['towers'] as List<dynamic>? ?? [];
      return towers.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> channelBackupAvailable() async {
    try {
      final data = await _request('GET', '/v1/channels/backup')
          as Map<String, dynamic>;
      final backup = data['multi_chan_backup'];
      return backup is Map && '${backup['multi_chan_backup'] ?? ''}'.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}
