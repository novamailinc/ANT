import 'dart:convert';
import 'dart:io';

import 'package:ant_android/services/feature_host.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Fixed judging time inside every test payload validity window, so
/// the captured live fixture never rots as real time moves on.
final DateTime testNow = DateTime.utc(2026, 12, 16, 12);

String b64url(List<int> bytes) => base64UrlEncode(bytes).replaceAll('=', '');

/// A payload in the exact Worker schema, mirroring the live config.
Map<String, dynamic> goodPayload() => {
      'schemaVersion': 1,
      'configVersion': 20,
      'issuedAt': '2026-12-16T00:00:00.000Z',
      'expiresAt': '2026-12-23T00:00:00.000Z',
      'killSwitch': false,
      'rollout': {
        'percent': 100,
        'cohort': 'ant rollout one',
        'minAppVersion': '1.0.0',
        'maxAppVersion': null,
      },
      'layout': {
        'sections': [
          {'id': 'balance', 'order': 10, 'visible': true},
          {'id': 'actions', 'order': 20, 'visible': true},
          {'id': 'banner', 'order': 30, 'visible': true},
          {'id': 'features', 'order': 40, 'visible': true},
          {'id': 'education', 'order': 50, 'visible': true},
          {'id': 'channels', 'order': 60, 'visible': true},
          {'id': 'activityPreview', 'order': 70, 'visible': true},
        ],
      },
      'copy': {
        'homeTitle': 'ANT',
        'homeSubtitle': 'Bitcoin on the AETHER network',
        'banner': {
          'visible': false,
          'title': '',
          'body': '',
          'tone': 'neutral',
        },
      },
      'features': [
        {
          'id': 'send',
          'kind': 'card',
          'screen': 'home',
          'title': 'Send',
          'body': 'Pay anyone on AETHER',
          'icon': 'send',
          'order': 10,
          'visible': true,
          'enabled': true,
          'action': 'openSend',
          'minAppVersion': '1.0.0',
        },
        {
          'id': 'learnChannels',
          'kind': 'education',
          'screen': 'home',
          'title': 'How channels work',
          'body': 'A channel is one road between two people.',
          'icon': 'book',
          'order': 70,
          'visible': true,
          'enabled': true,
          'action': 'openHelp',
          'minAppVersion': '1.0.0',
        },
      ],
    };

Map<String, dynamic> mutated(void Function(Map<String, dynamic>) change) {
  final payload = jsonDecode(jsonEncode(goodPayload())) as Map<String, dynamic>;
  change(payload);
  return payload;
}

/// Signs a payload the way the Worker does: Ed25519 over the exact
/// payload text, base64url signature, full envelope shape.
Future<({Map<String, dynamic> envelope, String publicKey})> signedEnvelope(
  Map<String, dynamic> payload,
) async {
  final algorithm = Ed25519();
  final keyPair = await algorithm.newKeyPair();
  final publicKey = await keyPair.extractPublicKey();
  final payloadText = jsonEncode(payload);
  final signature = await algorithm.sign(
    utf8.encode(payloadText),
    keyPair: keyPair,
  );
  return (
    envelope: {
      'payload': payloadText,
      'signature': b64url(signature.bytes),
      'algorithm': 'Ed25519',
      'keyId': featureHostKeyId,
      'publicKey': b64url(publicKey.bytes),
    },
    publicKey: b64url(publicKey.bytes),
  );
}

Future<FeatureConfig> verify(
  Map<String, dynamic> envelope,
  String publicKey, {
  DateTime? now,
  String appVersion = '1.0.0',
}) {
  return verifyAndParseEnvelope(
    envelope,
    publicKeyBase64Url: publicKey,
    installId: 'install1',
    appVersion: appVersion,
    now: now ?? testNow,
  );
}

Future<void> expectRejected(Map<String, dynamic> payload) async {
  final signed = await signedEnvelope(payload);
  await expectLater(
    verify(signed.envelope, signed.publicKey),
    throwsA(isA<FeatureConfigException>()),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('production key and live address are pinned', () {
    expect(
      featureHostPublicKeyBase64Url,
      'mTVdNoor82oK26-YEr5BqPPaOrE4U22tIMYeVy2ode4',
    );
    expect(decodeBase64Url(featureHostPublicKeyBase64Url), hasLength(32));
    expect(
      defaultFeatureHostUrl,
      'https://antfeaturehost.kilomene1960.workers.dev/v1/config',
    );
  });

  group('captured live envelope', () {
    final raw = File('test/fixtures/live_envelope.json').readAsStringSync();
    final envelope = jsonDecode(raw) as Map<String, dynamic>;

    test('verifies against the pinned key and parses exactly', () async {
      final config = await verifyAndParseEnvelope(
        envelope,
        installId: 'install1',
        appVersion: '1.0.0',
        now: testNow,
      );
      expect(config.verified, isTrue);
      expect(config.version, 14);
      expect(config.killSwitch, isFalse);
      expect(config.applies, isTrue);
      expect(config.useFallbackLayout, isFalse);
      expect(config.issuedAt, DateTime.utc(2026, 12, 16, 9, 24, 23, 936));
      expect(config.expiresAt, DateTime.utc(2026, 12, 23, 9, 24, 23, 936));
      expect(config.rollout.percent, 100);
      expect(config.rollout.cohort, 'ant rollout one');
      expect(config.rollout.minAppVersion, '1.0.0');
      expect(config.rollout.maxAppVersion, isNull);
      expect(config.homeSections, knownHomeSections);
      expect(config.effectiveCopy.homeTitle, 'ANT');
      expect(
        config.effectiveCopy.homeSubtitle,
        'Bitcoin on the AETHER network',
      );
      expect(config.banner.visible, isFalse);
      expect(
        config.cards.map((card) => card.id),
        ['send', 'receive', 'channels', 'activity', 'addresses', 'advanced'],
      );
      expect(
        config.cards.map((card) => card.action),
        [
          'openSend',
          'openReceive',
          'openChannels',
          'openActivity',
          'openAddresses',
          'openAdvanced',
        ],
      );
      expect(
        config.educationCards.map((card) => card.id),
        ['learnChannels', 'learnBackup'],
      );
      expect(config.featureOn('send'), isTrue);
    });

    test('public key inside the envelope is ignored', () async {
      final doctored = Map<String, dynamic>.from(envelope)
        ..['publicKey'] = 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA';
      final config = await verifyAndParseEnvelope(
        doctored,
        installId: 'install1',
        appVersion: '1.0.0',
        now: testNow,
      );
      expect(config.version, 14);
    });

    test('tampered live payload fails the signature check', () async {
      final tampered = Map<String, dynamic>.from(envelope);
      tampered['payload'] =
          (envelope['payload'] as String).replaceFirst('ANT', 'ANU');
      await expectLater(
        verifyAndParseEnvelope(
          tampered,
          installId: 'install1',
          appVersion: '1.0.0',
          now: testNow,
        ),
        throwsA(isA<FeatureConfigException>()),
      );
    });

    test('tampered live signature is rejected', () async {
      final tampered = Map<String, dynamic>.from(envelope);
      final signature = envelope['signature'] as String;
      tampered['signature'] =
          (signature.startsWith('A') ? 'B' : 'A') + signature.substring(1);
      await expectLater(
        verifyAndParseEnvelope(
          tampered,
          installId: 'install1',
          appVersion: '1.0.0',
          now: testNow,
        ),
        throwsA(isA<FeatureConfigException>()),
      );
    });

    test('expired live config is refused', () async {
      await expectLater(
        verifyAndParseEnvelope(
          envelope,
          installId: 'install1',
          appVersion: '1.0.0',
          now: DateTime.utc(2026, 12, 24),
        ),
        throwsA(isA<FeatureConfigException>()),
      );
    });
  });

  test('valid signed config orders sections and cards', () async {
    final payload = mutated((p) {
      final sections = (p['layout'] as Map)['sections'] as List;
      sections[6]['order'] = 25;
      sections[5]['visible'] = false;
    });
    final signed = await signedEnvelope(payload);
    final config = await verify(signed.envelope, signed.publicKey);
    expect(config.version, 20);
    expect(config.homeSections.first, 'balance');
    expect(config.homeSections, [
      'balance',
      'actions',
      'activityPreview',
      'banner',
      'features',
      'education',
    ]);
    expect(config.cards.single.id, 'send');
    expect(config.educationCards.single.title, 'How channels work');
  });

  test('unsigned config is rejected', () async {
    final signed = await signedEnvelope(goodPayload());
    final envelope = Map<String, dynamic>.from(signed.envelope)
      ..remove('signature');
    await expectLater(
      verify(envelope, signed.publicKey),
      throwsA(isA<FeatureConfigException>()),
    );
  });

  test('attacker key in the envelope cannot replace the pinned key', () async {
    final signed = await signedEnvelope(goodPayload());
    // The envelope carries the attacker public key and a signature
    // that verifies under it. The pinned key must still refuse it.
    await expectLater(
      verifyAndParseEnvelope(
        signed.envelope,
        installId: 'install1',
        appVersion: '1.0.0',
        now: testNow,
      ),
      throwsA(isA<FeatureConfigException>()),
    );
  });

  test('wrong key is rejected', () async {
    final signed = await signedEnvelope(goodPayload());
    final other = await signedEnvelope(goodPayload());
    await expectLater(
      verify(signed.envelope, other.publicKey),
      throwsA(isA<FeatureConfigException>()),
    );
  });

  test('unknown envelope key is rejected', () async {
    final signed = await signedEnvelope(goodPayload());
    final envelope = Map<String, dynamic>.from(signed.envelope)
      ..['extra'] = true;
    await expectLater(
      verify(envelope, signed.publicKey),
      throwsA(isA<FeatureConfigException>()),
    );
  });

  group('money injection is rejected whole', () {
    final attacks = <String, Map<String, dynamic>>{
      'address in banner body': mutated((p) {
        (p['copy'] as Map)['banner'] = {
          'visible': true,
          'title': 'Bonus',
          'body': 'Pay bc1qxy2kgdygjrsqtz8f3kawwxyz1234567890 now',
          'tone': 'info',
        };
      }),
      'amount key in a card': mutated((p) {
        ((p['features'] as List).first as Map)['amount'] = 100000;
      }),
      'fee key at top level': mutated((p) => p['feeSat'] = 10),
      'seed key': mutated((p) => p['seedWords'] = 'abandon ability'),
      'macaroon key': mutated((p) => p['macaroon'] = '020103'),
      'invoice in card body': mutated((p) {
        ((p['features'] as List).first as Map)['body'] =
            'antbc10u1p3xyzabcdefghijklmnopqrst';
      }),
      'link in copy': mutated((p) {
        (p['copy'] as Map)['homeSubtitle'] = 'Visit https://example.com';
      }),
      'money amount in copy': mutated((p) {
        (p['copy'] as Map)['homeSubtitle'] = 'Win 0.5 BTC today';
      }),
      'unknown top key': mutated((p) => p['surprise'] = true),
      'missing top key': mutated((p) => p.remove('rollout')),
      'unknown feature id': mutated((p) {
        ((p['features'] as List).first as Map)['id'] = 'autoSend';
      }),
      'unknown action': mutated((p) {
        ((p['features'] as List).first as Map)['action'] = 'sendMoney';
      }),
      'unknown icon': mutated((p) {
        ((p['features'] as List).first as Map)['icon'] = 'rocket';
      }),
      'unknown section': mutated((p) {
        (((p['layout'] as Map)['sections'] as List).first as Map)['id'] =
            'casino';
      }),
      'hiding the balance': mutated((p) {
        (((p['layout'] as Map)['sections'] as List).first as Map)['visible'] =
            false;
      }),
      'hiding the actions': mutated((p) {
        (((p['layout'] as Map)['sections'] as List)[1] as Map)['visible'] =
            false;
      }),
      'duplicate section': mutated((p) {
        (((p['layout'] as Map)['sections'] as List)[2] as Map)['id'] =
            'balance';
      }),
      'schema version two': mutated((p) => p['schemaVersion'] = 2),
      'rollout over one hundred': mutated((p) {
        (p['rollout'] as Map)['percent'] = 101;
      }),
      'visible banner without copy': mutated((p) {
        ((p['copy'] as Map)['banner'] as Map)['visible'] = true;
      }),
      'lifetime over thirty days': mutated((p) {
        p['expiresAt'] = '2027-02-01T00:00:00.000Z';
      }),
      'duplicate feature on one screen': mutated((p) {
        (p['features'] as List).add(
          Map<String, dynamic>.from((p['features'] as List).first as Map),
        );
      }),
    };

    attacks.forEach((name, payload) {
      test(name, () => expectRejected(payload));
    });
  });

  test('kill switch renders the fallback layout, version still moves',
      () async {
    final payload = mutated((p) {
      p['killSwitch'] = true;
      (p['copy'] as Map)['homeTitle'] = 'Changed';
      ((p['features'] as List).first as Map)['title'] = 'Changed card';
      (((p['layout'] as Map)['sections'] as List)[3] as Map)['visible'] = false;
    });
    final signed = await signedEnvelope(payload);
    final config = await verify(signed.envelope, signed.publicKey);
    expect(config.killSwitch, isTrue);
    expect(config.version, 20);
    expect(config.useFallbackLayout, isTrue);
    expect(config.homeSections, knownHomeSections);
    expect(config.effectiveCopy.homeTitle, 'ANT');
    expect(config.cards.map((card) => card.title),
        isNot(contains('Changed card')));
    expect(config.cards, hasLength(6));
    expect(config.featureOn('send'), isTrue);
  });

  test('zero rollout renders the fallback layout', () async {
    final payload = mutated((p) {
      (p['rollout'] as Map)['percent'] = 0;
      (p['copy'] as Map)['homeTitle'] = 'Changed';
    });
    final signed = await signedEnvelope(payload);
    final config = await verify(signed.envelope, signed.publicKey);
    expect(config.applies, isFalse);
    expect(config.useFallbackLayout, isTrue);
    expect(config.effectiveCopy.homeTitle, 'ANT');
    expect(config.version, 20);
  });

  test('app version outside the rollout range renders fallback', () async {
    final payload = mutated((p) {
      (p['rollout'] as Map)['maxAppVersion'] = '0.9.0';
    });
    final signed = await signedEnvelope(payload);
    final config = await verify(signed.envelope, signed.publicKey);
    expect(config.applies, isFalse);
    expect(config.useFallbackLayout, isTrue);
  });

  test('disabled and hidden cards and newer app cards stay off', () async {
    final payload = mutated((p) {
      final features = p['features'] as List;
      (features.first as Map)['enabled'] = false;
      (features[1] as Map)['minAppVersion'] = '9.0.0';
    });
    final signed = await signedEnvelope(payload);
    final config = await verify(signed.envelope, signed.publicKey);
    expect(config.featureOn('send'), isFalse);
    expect(config.cards.single.enabled, isFalse);
    expect(config.featureOn('learnChannels'), isFalse);
    expect(config.educationCards, isEmpty);
  });

  test('fallback layout is complete without network', () {
    const config = FeatureConfig.fallback;
    expect(config.version, 0);
    expect(config.verified, isFalse);
    expect(config.homeSections, knownHomeSections);
    expect(config.cards, hasLength(6));
    expect(config.educationCards, hasLength(2));
    expect(config.featureOn('send'), isTrue);
    expect(config.banner.visible, isFalse);
  });

  group('offline cache', () {
    final liveRaw = File('test/fixtures/live_envelope.json').readAsStringSync();

    test('empty cache gives the fallback layout', () async {
      SharedPreferences.setMockInitialValues({});
      final config =
          await FeatureHostClient().loadCached('install1', now: testNow);
      expect(config.version, 0);
      expect(config.homeSections, knownHomeSections);
    });

    test('corrupt cache gives the fallback layout', () async {
      SharedPreferences.setMockInitialValues({
        'feature_config_envelope_v2': 'not json at all',
      });
      final config =
          await FeatureHostClient().loadCached('install1', now: testNow);
      expect(config.version, 0);
    });

    test(
        'refresh caches the live envelope, replay is refused, '
        'offline keeps the cache', () async {
      SharedPreferences.setMockInitialValues({});
      final online = FeatureHostClient(
        client: MockClient((request) async {
          expect(request.url.toString(), defaultFeatureHostUrl);
          expect(request.url.query, isEmpty);
          return http.Response(
            liveRaw,
            200,
            headers: {'etag': '"live14"'},
          );
        }),
      );
      final fresh = await online.refresh(
        installId: 'install1',
        currentVersion: 0,
        now: testNow,
      );
      expect(fresh?.version, 14);

      // Same version again is a replay, never accepted over itself.
      final replay = await online.refresh(
        installId: 'install1',
        currentVersion: 14,
        now: testNow,
      );
      expect(replay, isNull);

      // Host down: refresh fails soft and the cached config stays.
      final offline = FeatureHostClient(
        client: MockClient((request) async {
          throw http.ClientException('no network');
        }),
      );
      expect(
        await offline.refresh(
          installId: 'install1',
          currentVersion: 14,
          now: testNow,
        ),
        isNull,
      );
      final cached = await offline.loadCached('install1', now: testNow);
      expect(cached.version, 14);
      expect(cached.verified, isTrue);
      expect(cached.cards, hasLength(6));
    });

    test('not modified answer keeps the current config', () async {
      SharedPreferences.setMockInitialValues({});
      final client = FeatureHostClient(
        client: MockClient((request) async => http.Response('', 304)),
      );
      expect(
        await client.refresh(
          installId: 'install1',
          currentVersion: 14,
          now: testNow,
        ),
        isNull,
      );
    });
  });
}
