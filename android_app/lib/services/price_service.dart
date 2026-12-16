/// Live BTC price in USD and NGN.
///
/// Primary source is CoinGecko. Coinbase is the fallback for USD only.
/// When every source fails the price is reported unavailable and the UI
/// says so plainly. A cached price is kept with its time so a short
/// network drop does not blank the fiat values, and stale values are
/// labelled with the time they were fetched.
library;

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class BtcPrice {
  const BtcPrice({
    this.usd,
    this.ngn,
    this.change24hUsd,
    required this.fetchedAt,
    required this.fromCache,
  });

  final double? usd;
  final double? ngn;
  final double? change24hUsd;
  final DateTime fetchedAt;
  final bool fromCache;

  bool get hasAny => usd != null || ngn != null;

  bool get isStale =>
      DateTime.now().difference(fetchedAt) > const Duration(minutes: 15);
}

class PriceService {
  PriceService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _cacheKey = 'btc_price_cache_v1';

  Future<BtcPrice?> fetch() async {
    final live = await _fromCoinGecko() ?? await _fromCoinbase();
    if (live != null) {
      await _saveCache(live);
      return live;
    }
    return _loadCache();
  }

  Future<BtcPrice?> _fromCoinGecko() async {
    try {
      final uri = Uri.parse(
        'https://api.coingecko.com/api/v3/simple/price'
        '?ids=bitcoin&vs_currencies=usd,ngn&include_24hr_change=true',
      );
      final response = await _client
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final bitcoin = data['bitcoin'] as Map<String, dynamic>?;
      if (bitcoin == null) return null;
      final usd = (bitcoin['usd'] as num?)?.toDouble();
      final ngn = (bitcoin['ngn'] as num?)?.toDouble();
      if (usd == null && ngn == null) return null;
      return BtcPrice(
        usd: usd,
        ngn: ngn,
        change24hUsd: (bitcoin['usd_24h_change'] as num?)?.toDouble(),
        fetchedAt: DateTime.now(),
        fromCache: false,
      );
    } catch (_) {
      return null;
    }
  }

  Future<BtcPrice?> _fromCoinbase() async {
    try {
      final uri = Uri.parse('https://api.coinbase.com/v2/prices/BTC-USD/spot');
      final response = await _client
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return null;
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final amount =
          double.tryParse('${(data['data'] as Map?)?['amount'] ?? ''}');
      if (amount == null) return null;
      return BtcPrice(usd: amount, fetchedAt: DateTime.now(), fromCache: false);
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveCache(BtcPrice price) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _cacheKey,
      jsonEncode({
        'usd': price.usd,
        'ngn': price.ngn,
        'change': price.change24hUsd,
        'at': price.fetchedAt.millisecondsSinceEpoch,
      }),
    );
  }

  Future<BtcPrice?> _loadCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return BtcPrice(
        usd: (data['usd'] as num?)?.toDouble(),
        ngn: (data['ngn'] as num?)?.toDouble(),
        change24hUsd: (data['change'] as num?)?.toDouble(),
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(data['at'] as int),
        fromCache: true,
      );
    } catch (_) {
      return null;
    }
  }
}
