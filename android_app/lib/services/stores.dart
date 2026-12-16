/// Local settings and address labels. Plain preferences only.
/// Secrets never live here. They stay in the Keystore backed store.
library;

import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'feature_host.dart';

class AppSettings {
  AppSettings({
    this.themeMode = 'system',
    this.featureHostUrl = defaultFeatureHostUrl,
    this.biometricUnlock = false,
    this.seedBackupVerified = false,
    this.installId = '',
  });

  String themeMode;
  String featureHostUrl;
  bool biometricUnlock;
  bool seedBackupVerified;
  String installId;
}

class SettingsStore {
  static const _prefix = 'settings_';

  Future<AppSettings> load() async {
    final prefs = await SharedPreferences.getInstance();
    var installId = prefs.getString('${_prefix}install_id') ?? '';
    if (installId.isEmpty) {
      final random = Random.secure();
      installId = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await prefs.setString('${_prefix}install_id', installId);
    }
    // Older builds paired with a remote node. The node now runs
    // inside the app, so the saved pairing values are deleted.
    await prefs.remove('${_prefix}node_url');
    await prefs.remove('${_prefix}trust_node_certificate');
    return AppSettings(
      themeMode: prefs.getString('${_prefix}theme_mode') ?? 'system',
      // Fresh installs and installs that never set an address use the
      // live feature host. A saved empty value means the same thing.
      featureHostUrl: _featureHostUrl(prefs),
      biometricUnlock: prefs.getBool('${_prefix}biometric_unlock') ?? false,
      seedBackupVerified:
          prefs.getBool('${_prefix}seed_backup_verified') ?? false,
      installId: installId,
    );
  }

  String _featureHostUrl(SharedPreferences prefs) {
    final saved = prefs.getString('${_prefix}feature_host_url')?.trim() ?? '';
    return saved.isEmpty ? defaultFeatureHostUrl : saved;
  }

  Future<void> save(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('${_prefix}theme_mode', settings.themeMode);
    await prefs.setString(
        '${_prefix}feature_host_url', settings.featureHostUrl);
    await prefs.setBool('${_prefix}biometric_unlock', settings.biometricUnlock);
    await prefs.setBool(
      '${_prefix}seed_backup_verified',
      settings.seedBackupVerified,
    );
  }
}

class AddressLabel {
  const AddressLabel({
    required this.address,
    required this.label,
    this.receivedSats,
  });

  final String address;
  final String label;
  final int? receivedSats;

  Map<String, dynamic> toJson() => {
        'address': address,
        'label': label,
        'receivedSats': receivedSats,
      };

  factory AddressLabel.fromJson(Map<String, dynamic> json) => AddressLabel(
        address: json['address'] as String,
        label: json['label'] as String,
        receivedSats: json['receivedSats'] as int?,
      );
}

/// Address labels live on the phone. The node stays the source of truth
/// for addresses and balances. Labels only name what the node reports.
class LabelStore {
  static const _key = 'address_labels_v1';

  Future<List<AddressLabel>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((item) => AddressLabel.fromJson(item as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(List<AddressLabel> labels) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(labels.map((label) => label.toJson()).toList()),
    );
  }
}
