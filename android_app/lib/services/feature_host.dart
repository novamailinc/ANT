/// Feature host client.
///
/// Signed, versioned config from the live ANT feature host can order
/// home sections, show or hide approved feature cards, change approved
/// copy, run a rollout and pull the global kill switch. That is all
/// it can do. The schema here matches the Worker validator in
/// feature_host/src/index.js exactly: same sections, same feature
/// cards, same copy, same rollout, same kill switch, same expiry and
/// same signed envelope.
///
/// Config can never touch money. Seed handling, signing, payment
/// confirmation, amount and fee review, channel confirmation, address
/// generation, key storage and safety warnings are native compiled
/// code. Any config that carries an address, an amount, a fee, a seed,
/// a password, a macaroon, an invoice or a link is rejected whole, and
/// the last good config stays in place. Unsigned config is rejected.
/// With the host down or the phone offline, the cached config or the
/// built in fallback layout keeps the wallet fully working.
library;

import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Live feature host config address. This is the default every fresh
/// install fetches. The fetch sends no identifiers, no query values
/// and no account headers, only an etag when one is saved.
const String defaultFeatureHostUrl =
    'https://antfeaturehost.kilomene1960.workers.dev/v1/config';

/// Pinned production Ed25519 public key for feature config, in the
/// base64url form published in feature_host/public_key.json. The app
/// verifies with this key only and ignores any public key that
/// arrives inside a response.
const String featureHostPublicKeyBase64Url =
    'mTVdNoor82oK26-YEr5BqPPaOrE4U22tIMYeVy2ode4';

/// Identifier of the pinned key, as published beside it.
const String featureHostKeyId = 'ant feature host key one';

/// Approved home sections, exactly as the Worker allows them.
const List<String> knownHomeSections = [
  'balance',
  'actions',
  'banner',
  'features',
  'education',
  'channels',
  'activityPreview',
];

/// Approved feature card identifiers, exactly as the Worker allows.
const List<String> knownFeatures = [
  'send',
  'receive',
  'activity',
  'addresses',
  'channels',
  'advanced',
  'settings',
  'backup',
  'watchtower',
  'peers',
  'help',
  'learnChannels',
  'learnBackup',
  'announcement',
];

const List<String> knownFeatureKinds = [
  'card',
  'banner',
  'education',
  'announcement',
];

/// Screens a feature card may sit on.
const List<String> knownCardScreens = [
  'home',
  'activity',
  'channels',
  'advanced',
  'settings',
];

/// Approved native icons a card may pick.
const List<String> knownCardIcons = [
  'send',
  'receive',
  'activity',
  'addresses',
  'channels',
  'advanced',
  'settings',
  'backup',
  'watchtower',
  'peers',
  'help',
  'shield',
  'bolt',
  'book',
  'bell',
];

/// Approved native actions a card may trigger. An action only opens
/// a native screen. Amounts, fees, addresses and confirmations on
/// that screen come only from native code and the node.
const List<String> knownCardActions = [
  'none',
  'openSend',
  'openReceive',
  'openActivity',
  'openAddresses',
  'openChannels',
  'openAdvanced',
  'openSettings',
  'openHelp',
];

const List<String> knownBannerTones = ['neutral', 'info', 'warning'];

class LayoutSection {
  const LayoutSection({
    required this.id,
    required this.order,
    required this.visible,
  });

  final String id;
  final int order;
  final bool visible;
}

class FeatureCard {
  const FeatureCard({
    required this.id,
    required this.kind,
    required this.screen,
    required this.title,
    required this.body,
    required this.icon,
    required this.order,
    required this.visible,
    required this.enabled,
    required this.action,
    required this.minAppVersion,
  });

  final String id;
  final String kind;
  final String screen;
  final String title;
  final String body;
  final String icon;
  final int order;
  final bool visible;
  final bool enabled;
  final String action;
  final String minAppVersion;
}

class BannerCopy {
  const BannerCopy({
    required this.visible,
    required this.title,
    required this.body,
    required this.tone,
  });

  final bool visible;
  final String title;
  final String body;
  final String tone;
}

class FeatureCopy {
  const FeatureCopy({
    required this.homeTitle,
    required this.homeSubtitle,
    required this.banner,
  });

  final String homeTitle;
  final String homeSubtitle;
  final BannerCopy banner;
}

class Rollout {
  const Rollout({
    required this.percent,
    required this.cohort,
    required this.minAppVersion,
    required this.maxAppVersion,
  });

  final int percent;
  final String cohort;
  final String minAppVersion;
  final String? maxAppVersion;
}

class FeatureConfig {
  const FeatureConfig({
    required this.version,
    required this.issuedAt,
    required this.expiresAt,
    required this.killSwitch,
    required this.rollout,
    required this.sections,
    required this.copy,
    required this.features,
    required this.verified,
    required this.applies,
    this.appVersion = '1.0.0',
  });

  /// The configVersion from the payload. Zero for the built in layout.
  final int version;
  final DateTime? issuedAt;
  final DateTime? expiresAt;

  /// Global kill switch. When true the compiled fallback layout is
  /// rendered and the rest of that config is ignored, while the
  /// version still advances so a later config can turn features back
  /// on with a higher version.
  final bool killSwitch;
  final Rollout rollout;

  /// Every section the config named, sorted by order.
  final List<LayoutSection> sections;
  final FeatureCopy copy;

  /// Every feature card the config named, sorted by order.
  final List<FeatureCard> features;

  /// True only when the signature verified against the pinned key.
  final bool verified;

  /// True when this device is inside the rollout and inside the app
  /// version range. Decided on the device. Nothing about the choice
  /// is ever sent to the server.
  final bool applies;

  /// The app version this config was judged against.
  final String appVersion;

  /// Built in safe layout. Ships inside the app, needs no network,
  /// and mirrors the Worker fallback config card for card.
  static const FeatureConfig fallback = FeatureConfig(
    version: 0,
    issuedAt: null,
    expiresAt: null,
    killSwitch: false,
    rollout: Rollout(
      percent: 100,
      cohort: 'ant rollout one',
      minAppVersion: '1.0.0',
      maxAppVersion: null,
    ),
    sections: [
      LayoutSection(id: 'balance', order: 10, visible: true),
      LayoutSection(id: 'actions', order: 20, visible: true),
      LayoutSection(id: 'banner', order: 30, visible: true),
      LayoutSection(id: 'features', order: 40, visible: true),
      LayoutSection(id: 'education', order: 50, visible: true),
      LayoutSection(id: 'channels', order: 60, visible: true),
      LayoutSection(id: 'activityPreview', order: 70, visible: true),
    ],
    copy: FeatureCopy(
      homeTitle: 'ANT',
      homeSubtitle: 'Bitcoin on the AETHER network',
      banner: BannerCopy(
        visible: false,
        title: '',
        body: '',
        tone: 'neutral',
      ),
    ),
    features: [
      FeatureCard(
        id: 'send',
        kind: 'card',
        screen: 'home',
        title: 'Send',
        body: 'Pay anyone on AETHER',
        icon: 'send',
        order: 10,
        visible: true,
        enabled: true,
        action: 'openSend',
        minAppVersion: '1.0.0',
      ),
      FeatureCard(
        id: 'receive',
        kind: 'card',
        screen: 'home',
        title: 'Receive',
        body: 'Show your code and get paid',
        icon: 'receive',
        order: 20,
        visible: true,
        enabled: true,
        action: 'openReceive',
        minAppVersion: '1.0.0',
      ),
      FeatureCard(
        id: 'channels',
        kind: 'card',
        screen: 'home',
        title: 'Channels',
        body: 'Your roads to other people',
        icon: 'channels',
        order: 30,
        visible: true,
        enabled: true,
        action: 'openChannels',
        minAppVersion: '1.0.0',
      ),
      FeatureCard(
        id: 'activity',
        kind: 'card',
        screen: 'home',
        title: 'Activity',
        body: 'What you sent and received',
        icon: 'activity',
        order: 40,
        visible: true,
        enabled: true,
        action: 'openActivity',
        minAppVersion: '1.0.0',
      ),
      FeatureCard(
        id: 'addresses',
        kind: 'card',
        screen: 'home',
        title: 'Addresses',
        body: 'Your receiving addresses',
        icon: 'addresses',
        order: 50,
        visible: true,
        enabled: true,
        action: 'openAddresses',
        minAppVersion: '1.0.0',
      ),
      FeatureCard(
        id: 'advanced',
        kind: 'card',
        screen: 'home',
        title: 'Advanced',
        body: 'Peers, backup and logs',
        icon: 'advanced',
        order: 60,
        visible: true,
        enabled: true,
        action: 'openAdvanced',
        minAppVersion: '1.0.0',
      ),
      FeatureCard(
        id: 'learnChannels',
        kind: 'education',
        screen: 'home',
        title: 'How channels work',
        body: 'A channel is one road between two people. '
            'Payments travel along roads to reach their person.',
        icon: 'book',
        order: 70,
        visible: true,
        enabled: true,
        action: 'openHelp',
        minAppVersion: '1.0.0',
      ),
      FeatureCard(
        id: 'learnBackup',
        kind: 'education',
        screen: 'home',
        title: 'Keep your backup safe',
        body: 'Your backup words live only with you. '
            'ANT never asks for them on a server.',
        icon: 'shield',
        order: 80,
        visible: true,
        enabled: true,
        action: 'openHelp',
        minAppVersion: '1.0.0',
      ),
    ],
    verified: false,
    applies: true,
  );

  /// True when the compiled fallback layout must render instead of
  /// this config: kill switch on, or this device outside the rollout.
  bool get useFallbackLayout => killSwitch || (verified && !applies);

  List<LayoutSection> get effectiveSections =>
      useFallbackLayout ? fallback.sections : sections;

  FeatureCopy get effectiveCopy => useFallbackLayout ? fallback.copy : copy;

  List<FeatureCard> get effectiveFeatures =>
      useFallbackLayout ? fallback.features : features;

  /// Visible home section identifiers in render order. Balance and
  /// actions can move but can never be hidden by config.
  List<String> get homeSections => [
        for (final section in effectiveSections)
          if (section.visible) section.id,
      ];

  bool _versionOk(FeatureCard card) =>
      _compareVersions(appVersion, card.minAppVersion) >= 0;

  /// Cards to render for one screen and set of kinds, in order.
  /// Hidden cards and cards needing a newer app are left out. A card
  /// with enabled false still renders, but does not respond.
  List<FeatureCard> cardsFor(String screen, Set<String> kinds) => [
        for (final card in effectiveFeatures)
          if (card.screen == screen &&
              kinds.contains(card.kind) &&
              card.visible &&
              _versionOk(card))
            card,
      ];

  /// Home feature cards, kind card, in order.
  List<FeatureCard> get cards => cardsFor('home', const {'card'});

  /// Home education and announcement cards, in order.
  List<FeatureCard> get educationCards =>
      cardsFor('home', const {'education', 'announcement'});

  /// Home banner cards, in order.
  List<FeatureCard> get bannerCards => cardsFor('home', const {'banner'});

  BannerCopy get banner => effectiveCopy.banner;

  /// True when an approved feature is present, visible, enabled and
  /// allowed on this app version in the layout being rendered.
  bool featureOn(String id) => effectiveFeatures.any(
        (card) =>
            card.id == id && card.visible && card.enabled && _versionOk(card),
      );
}

class FeatureConfigException implements Exception {
  FeatureConfigException(this.reason);
  final String reason;
  @override
  String toString() => reason;
}

/// Key fragments that must never appear anywhere in remote config,
/// mirroring the Worker validator. Their presence means someone is
/// trying to inject money, identity or code behaviour, so the whole
/// config is refused.
const List<String> _forbiddenKeyParts = [
  'amount',
  'fee',
  'address',
  'seed',
  'mnemonic',
  'privatekey',
  'balance',
  'wallet',
  'recipient',
  'destination',
  'invoice',
  'payment',
  'price',
  'satoshi',
  'sats',
  'btc',
  'xpub',
  'script',
  'code',
  'html',
  'url',
  'link',
  'deeplink',
  'redirect',
  'channelid',
  'nodeid',
  'password',
  'secret',
  'token',
  'apikey',
  'key',
  'account',
  'user',
  'email',
  'phone',
  'macaroon',
  'payreq',
];

/// Text shapes that must never appear in any config string, mirroring
/// the Worker validator.
final List<RegExp> _forbiddenText = [
  RegExp(r'https?:', caseSensitive: false),
  RegExp(r'www\.', caseSensitive: false),
  RegExp(r'[<>]'),
  RegExp(r'javascript:', caseSensitive: false),
  RegExp(r'data:', caseSensitive: false),
  RegExp(r'bitcoin:', caseSensitive: false),
  RegExp(r'lightning:', caseSensitive: false),
  RegExp(r'\blnbc', caseSensitive: false),
  RegExp(r'\bantbc', caseSensitive: false),
  RegExp(r'\bbc1[a-z0-9]{8,}', caseSensitive: false),
  RegExp(r'\btb1[a-z0-9]{8,}', caseSensitive: false),
  RegExp(r'\bxpub', caseSensitive: false),
  RegExp(r'[0-9a-f]{40,}', caseSensitive: false),
  RegExp(
    r'\d+(\.\d+)?\s*(btc|sats?|satoshis?|usd|ngn)\b',
    caseSensitive: false,
  ),
  RegExp(r'\$\s*\d'),
  RegExp(
    r'\b(seed phrase|private key|recovery words)\b.*\b(is|are|:)\b',
    caseSensitive: false,
  ),
];

Never _reject(String reason) =>
    throw FeatureConfigException('Config rejected. $reason');

void _scanForInjection(dynamic node, String path) {
  if (node is Map) {
    for (final entry in node.entries) {
      final normalized =
          '${entry.key}'.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
      for (final part in _forbiddenKeyParts) {
        if (normalized.contains(part)) {
          _reject('Forbidden key at $path.${entry.key}.');
        }
      }
      _scanForInjection(entry.value, '$path.${entry.key}');
    }
  } else if (node is List) {
    for (var i = 0; i < node.length; i++) {
      _scanForInjection(node[i], '$path[$i]');
    }
  } else if (node is String) {
    for (final pattern in _forbiddenText) {
      if (pattern.hasMatch(node)) {
        _reject('Forbidden content at $path.');
      }
    }
  }
}

Map<String, dynamic> _object(
  dynamic value,
  String path,
  List<String> allowedKeys,
) {
  if (value is! Map) _reject('$path must be an object.');
  final map = <String, dynamic>{};
  for (final entry in value.entries) {
    map['${entry.key}'] = entry.value;
  }
  for (final key in map.keys) {
    if (!allowedKeys.contains(key)) _reject('Unknown key $path.$key.');
  }
  for (final key in allowedKeys) {
    if (!map.containsKey(key)) _reject('Missing key $path.$key.');
  }
  return map;
}

String _text(
  dynamic value,
  String path,
  int maxLength, {
  bool allowEmpty = false,
}) {
  if (value is! String) _reject('$path must be text.');
  if (!allowEmpty && value.trim().isEmpty) _reject('$path must not be empty.');
  if (value.length > maxLength) _reject('$path is too long.');
  return value;
}

int _intIn(dynamic value, String path, int min, int max) {
  if (value is! int || value < min || value > max) {
    _reject('$path must be a whole number from $min to $max.');
  }
  return value;
}

bool _bool(dynamic value, String path) {
  if (value is! bool) _reject('$path must be true or false.');
  return value;
}

String _choice(dynamic value, String path, List<String> allowed) {
  if (value is! String || !allowed.contains(value)) {
    _reject('$path is not approved.');
  }
  return value;
}

final RegExp _versionShape = RegExp(r'^\d+\.\d+\.\d+$');

String _version(dynamic value, String path) {
  if (value is! String || !_versionShape.hasMatch(value)) {
    _reject('$path must look like 1.0.0.');
  }
  return value;
}

DateTime _date(dynamic value, String path) {
  if (value is! String) _reject('$path must be a date.');
  final parsed = DateTime.tryParse(value);
  if (parsed == null) _reject('$path must be a date.');
  return parsed.toUtc();
}

/// Parses and validates a config payload against the Worker schema,
/// exactly. Throws on anything outside the approved shape. Pure
/// function, covered by tests. [now] judges expiry and defaults to
/// the device clock.
FeatureConfig parseFeaturePayload(
  Map<String, dynamic> payload, {
  required String installId,
  required String appVersion,
  DateTime? now,
}) {
  _scanForInjection(payload, 'payload');
  final root = _object(payload, 'config', const [
    'schemaVersion',
    'configVersion',
    'issuedAt',
    'expiresAt',
    'killSwitch',
    'rollout',
    'layout',
    'copy',
    'features',
  ]);

  if (root['schemaVersion'] != 1) _reject('schemaVersion must be 1.');
  final version = _intIn(root['configVersion'], 'configVersion', 1, 1000000000);
  final killSwitch = _bool(root['killSwitch'], 'killSwitch');
  final issuedAt = _date(root['issuedAt'], 'issuedAt');
  final expiresAt = _date(root['expiresAt'], 'expiresAt');
  if (!expiresAt.isAfter(issuedAt)) {
    _reject('expiresAt must be after issuedAt.');
  }
  if (expiresAt.difference(issuedAt) > const Duration(days: 30)) {
    _reject('Config lifetime must be 30 days or less.');
  }
  final judgedAt = (now ?? DateTime.now()).toUtc();
  if (!judgedAt.isBefore(expiresAt)) _reject('Config has expired.');

  final rolloutMap = _object(root['rollout'], 'rollout', const [
    'percent',
    'cohort',
    'minAppVersion',
    'maxAppVersion',
  ]);
  final rollout = Rollout(
    percent: _intIn(rolloutMap['percent'], 'rollout.percent', 0, 100),
    cohort: _text(rolloutMap['cohort'], 'rollout.cohort', 64),
    minAppVersion:
        _version(rolloutMap['minAppVersion'], 'rollout.minAppVersion'),
    maxAppVersion: rolloutMap['maxAppVersion'] == null
        ? null
        : _version(rolloutMap['maxAppVersion'], 'rollout.maxAppVersion'),
  );

  final layout = _object(root['layout'], 'layout', const ['sections']);
  final rawSections = layout['sections'];
  if (rawSections is! List ||
      rawSections.isEmpty ||
      rawSections.length > knownHomeSections.length) {
    _reject('layout.sections has a bad size.');
  }
  final sections = <LayoutSection>[];
  final seenSections = <String>{};
  for (var i = 0; i < rawSections.length; i++) {
    final path = 'layout.sections[$i]';
    final map = _object(rawSections[i], path, const ['id', 'order', 'visible']);
    final id = _choice(map['id'], '$path.id', knownHomeSections);
    if (!seenSections.add(id)) _reject('$path.id is repeated.');
    final visible = _bool(map['visible'], '$path.visible');
    // Balance and actions are the wallet itself. Config may move
    // them, never hide them.
    if ((id == 'balance' || id == 'actions') && !visible) {
      _reject('$path.visible must stay true.');
    }
    sections.add(
      LayoutSection(
        id: id,
        order: _intIn(map['order'], '$path.order', 0, 1000),
        visible: visible,
      ),
    );
  }
  if (!seenSections.contains('balance') || !seenSections.contains('actions')) {
    _reject('layout.sections must include balance and actions.');
  }
  sections.sort((a, b) => a.order.compareTo(b.order));

  final copyMap = _object(root['copy'], 'copy', const [
    'homeTitle',
    'homeSubtitle',
    'banner',
  ]);
  final bannerMap = _object(copyMap['banner'], 'copy.banner', const [
    'visible',
    'title',
    'body',
    'tone',
  ]);
  final banner = BannerCopy(
    visible: _bool(bannerMap['visible'], 'copy.banner.visible'),
    title: _text(bannerMap['title'], 'copy.banner.title', 60, allowEmpty: true),
    body: _text(bannerMap['body'], 'copy.banner.body', 180, allowEmpty: true),
    tone: _choice(bannerMap['tone'], 'copy.banner.tone', knownBannerTones),
  );
  if (banner.visible &&
      (banner.title.trim().isEmpty || banner.body.trim().isEmpty)) {
    _reject('A visible banner needs a title and a body.');
  }
  final copy = FeatureCopy(
    homeTitle: _text(copyMap['homeTitle'], 'copy.homeTitle', 40),
    homeSubtitle: _text(copyMap['homeSubtitle'], 'copy.homeSubtitle', 90),
    banner: banner,
  );

  final rawFeatures = root['features'];
  if (rawFeatures is! List || rawFeatures.length > 24) {
    _reject('features must be a list of 24 or fewer.');
  }
  final features = <FeatureCard>[];
  final seenFeatures = <String>{};
  for (var i = 0; i < rawFeatures.length; i++) {
    final path = 'features[$i]';
    final map = _object(rawFeatures[i], path, const [
      'id',
      'kind',
      'screen',
      'title',
      'body',
      'icon',
      'order',
      'visible',
      'enabled',
      'action',
      'minAppVersion',
    ]);
    final id = _choice(map['id'], '$path.id', knownFeatures);
    final screen = _choice(map['screen'], '$path.screen', knownCardScreens);
    if (!seenFeatures.add('$screen:$id')) {
      _reject('$path repeats a feature on one screen.');
    }
    features.add(
      FeatureCard(
        id: id,
        kind: _choice(map['kind'], '$path.kind', knownFeatureKinds),
        screen: screen,
        title: _text(map['title'], '$path.title', 60),
        body: _text(map['body'], '$path.body', 220, allowEmpty: true),
        icon: _choice(map['icon'], '$path.icon', knownCardIcons),
        order: _intIn(map['order'], '$path.order', 0, 1000),
        visible: _bool(map['visible'], '$path.visible'),
        enabled: _bool(map['enabled'], '$path.enabled'),
        action: _choice(map['action'], '$path.action', knownCardActions),
        minAppVersion: _version(map['minAppVersion'], '$path.minAppVersion'),
      ),
    );
  }
  features.sort((a, b) => a.order.compareTo(b.order));

  final inVersionRange =
      _compareVersions(appVersion, rollout.minAppVersion) >= 0 &&
          (rollout.maxAppVersion == null ||
              _compareVersions(appVersion, rollout.maxAppVersion!) <= 0);
  final inRollout = _rolloutBucket(installId, rollout.cohort) < rollout.percent;

  return FeatureConfig(
    version: version,
    issuedAt: issuedAt,
    expiresAt: expiresAt,
    killSwitch: killSwitch,
    rollout: rollout,
    sections: sections,
    copy: copy,
    features: features,
    verified: true,
    applies: inVersionRange && inRollout,
    appVersion: appVersion,
  );
}

/// Rollout bucket from a random value stored only on this device,
/// hashed with the cohort name. Nothing about the device is sent to
/// the server. A fresh cohort name gives a fresh shuffle.
int _rolloutBucket(String installId, String cohort) {
  var hash = 0x811c9dc5;
  for (final unit in '$installId:$cohort'.codeUnits) {
    hash = ((hash ^ unit) * 0x01000193) & 0x7fffffff;
  }
  return hash % 100;
}

int _compareVersions(String a, String b) {
  final left = a.split('.').map((part) => int.tryParse(part) ?? 0).toList();
  final right = b.split('.').map((part) => int.tryParse(part) ?? 0).toList();
  for (var i = 0; i < 3; i++) {
    final l = i < left.length ? left[i] : 0;
    final r = i < right.length ? right[i] : 0;
    if (l != r) return l.compareTo(r);
  }
  return 0;
}

/// Decodes base64url, with or without padding. Plain base64 is also
/// accepted so a key copied in either form still works.
List<int> decodeBase64Url(String text) {
  var normalized = text.trim().replaceAll('-', '+').replaceAll('_', '/');
  final remainder = normalized.length % 4;
  if (remainder != 0) normalized += '=' * (4 - remainder);
  return base64Decode(normalized);
}

/// Verifies a signed envelope and parses it.
///
/// Envelope shape, exactly as the Worker sends it:
/// {
///   "payload": "canonical JSON text of the config",
///   "signature": "base64url Ed25519 signature over the payload bytes",
///   "algorithm": "Ed25519",
///   "keyId": "ant feature host key one",
///   "publicKey": "ignored, the pinned key is the only authority"
/// }
///
/// Signing the exact payload text avoids any canonical JSON guessing.
/// The signature is verified first, then the payload is parsed, then
/// the schema, the expiry and the version are checked by the caller.
Future<FeatureConfig> verifyAndParseEnvelope(
  Map<String, dynamic> envelope, {
  String publicKeyBase64Url = featureHostPublicKeyBase64Url,
  required String installId,
  required String appVersion,
  DateTime? now,
}) async {
  const allowedKeys = {
    'payload',
    'signature',
    'algorithm',
    'keyId',
    'publicKey'
  };
  for (final key in envelope.keys) {
    if (!allowedKeys.contains(key)) _reject('Unknown envelope key $key.');
  }
  final payload = envelope['payload'];
  final signature = envelope['signature'];
  if (payload is! String || payload.isEmpty) _reject('Missing payload.');
  if (signature is! String || signature.isEmpty) {
    _reject('Unsigned config.');
  }
  if (envelope['algorithm'] != 'Ed25519') _reject('Unknown algorithm.');
  if (envelope['keyId'] != featureHostKeyId) _reject('Unknown key.');
  // envelope publicKey is deliberately never read. Only the pinned
  // key above can make a config trustworthy.
  List<int> signatureBytes;
  List<int> publicKeyBytes;
  try {
    signatureBytes = decodeBase64Url(signature);
    publicKeyBytes = decodeBase64Url(publicKeyBase64Url);
  } catch (_) {
    _reject('Bad signature encoding.');
  }
  if (signatureBytes.length != 64 || publicKeyBytes.length != 32) {
    _reject('Bad signature encoding.');
  }
  final valid = await Ed25519().verify(
    utf8.encode(payload),
    signature: Signature(
      signatureBytes,
      publicKey: SimplePublicKey(publicKeyBytes, type: KeyPairType.ed25519),
    ),
  );
  if (!valid) _reject('Signature does not verify.');
  dynamic decoded;
  try {
    decoded = jsonDecode(payload);
  } catch (_) {
    _reject('Payload is not JSON.');
  }
  if (decoded is! Map<String, dynamic>) _reject('Payload is not an object.');
  return parseFeaturePayload(
    decoded,
    installId: installId,
    appVersion: appVersion,
    now: now,
  );
}

class FeatureHostClient {
  FeatureHostClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const _cacheKey = 'feature_config_envelope_v2';
  static const _etagKey = 'feature_config_etag_v2';
  static const appVersion = '1.0.0';

  /// Loads the cached config, or the fallback when there is none, the
  /// cache is corrupt, or the cached config has expired. This is the
  /// offline path: the wallet works fully with no network.
  Future<FeatureConfig> loadCached(String installId, {DateTime? now}) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_cacheKey);
    if (raw == null) return FeatureConfig.fallback;
    try {
      final envelope = jsonDecode(raw) as Map<String, dynamic>;
      return await verifyAndParseEnvelope(
        envelope,
        installId: installId,
        appVersion: appVersion,
        now: now,
      );
    } catch (_) {
      return FeatureConfig.fallback;
    }
  }

  /// Fetches fresh config. Returns the new config, or null when the
  /// fetch or verification failed, the config is not newer than the
  /// one already held, or the host says nothing changed. In every
  /// null case the caller keeps the last good config. The exact
  /// envelope bytes are saved as the offline cache only after every
  /// check passes, so an old captured config can never be replayed
  /// over a newer one.
  Future<FeatureConfig?> refresh({
    String url = defaultFeatureHostUrl,
    required String installId,
    required int currentVersion,
    DateTime? now,
  }) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme != 'https') return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final etag = prefs.getString(_etagKey);
      final response = await _client.get(
        uri,
        headers: {
          'Accept': 'application/json',
          if (etag != null && etag.isNotEmpty) 'If-None-Match': etag,
        },
      ).timeout(const Duration(seconds: 15));
      if (response.statusCode != 200) return null;
      final envelope = jsonDecode(response.body) as Map<String, dynamic>;
      final config = await verifyAndParseEnvelope(
        envelope,
        installId: installId,
        appVersion: appVersion,
        now: now,
      );
      if (config.version <= currentVersion) return null;
      await prefs.setString(_cacheKey, response.body);
      final freshEtag = response.headers['etag'];
      if (freshEtag != null && freshEtag.isNotEmpty) {
        await prefs.setString(_etagKey, freshEtag);
      }
      return config;
    } catch (_) {
      return null;
    }
  }
}
