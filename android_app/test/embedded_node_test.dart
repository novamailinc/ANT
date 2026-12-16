/// Embedded node channel contract and first run proof.
///
/// The node runs inside the app. These tests pin the platform
/// channel contract the native side implements, and prove the
/// normal flow and Settings carry no pairing, address or credential
/// fields. Sample values only. No real node, no real money.
library;

import 'package:ant_android/core/app_controller.dart';
import 'package:ant_android/screens/settings_screen.dart';
import 'package:ant_android/screens/wallet_create_screen.dart';
import 'package:ant_android/screens/wallet_unlock_screen.dart';
import 'package:ant_android/services/embedded_node.dart';
import 'package:ant_android/theme/ant_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel(EmbeddedNode.channelName);

void _mockNode(Future<dynamic> Function(MethodCall call) handler) {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_channel, handler);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('startNode returns the wallet state from the native side', () async {
    final calls = <String>[];
    _mockNode((call) async {
      calls.add(call.method);
      return {'state': 'NON_EXISTING'};
    });
    final node = EmbeddedNode();
    expect(await node.startNode(), 'NON_EXISTING');
    expect(calls, ['startNode']);
  });

  test('getInfo parses camel case and snake case fields', () async {
    _mockNode((call) async => {
          'identity_pubkey': '02abc',
          'alias': 'ANT',
          'block_height': 900000,
          'synced_to_chain': false,
          'num_peers': 2,
          'num_active_channels': 1,
          'chains': [
            {'network': 'bitcoin mainnet'},
          ],
          'syncProgress': 0.5,
          'batteryPercent': 82,
          'dataBytes': 1048576,
        });
    final info = await EmbeddedNode().getInfo();
    expect(info.identityPubkey, '02abc');
    expect(info.blockHeight, 900000);
    expect(info.syncedToChain, isFalse);
    expect(info.syncProgress, 0.5);
    expect(info.batteryPercent, 82);
    expect(info.dataBytes, 1048576);
    expect(info.isMainnet, isTrue);
  });

  test('genSeed requires exactly 24 words', () async {
    _mockNode((call) async => {
          'words': List.filled(24, 'abandon'),
        });
    expect((await EmbeddedNode().genSeed()).length, 24);

    _mockNode((call) async => {
          'words': ['only', 'three', 'words'],
        });
    expect(
      () => EmbeddedNode().genSeed(),
      throwsA(isA<NodeException>()),
    );
  });

  test('money calls pass amounts and never a credential', () async {
    final seen = <MethodCall>[];
    _mockNode((call) async {
      seen.add(call);
      return {'txid': 'abc', 'paymentRequest': 'antbc1sample'};
    });
    final node = EmbeddedNode();
    await node.openChannel('03peer', 1000000);
    await node.addInvoice(5000, 'ANT payment');
    await node.payInvoice('antbc1sample');
    await node.sendCoins('bc1qsample', 2500);
    for (final call in seen) {
      final args = '${call.arguments}'.toLowerCase();
      expect(args.contains('macaroon'), isFalse, reason: call.method);
      expect(args.contains('password'), isFalse, reason: call.method);
    }
    expect(seen.first.arguments['amountSats'], 1000000);
  });

  test('platform errors surface as plain node errors', () async {
    _mockNode((call) async {
      throw PlatformException(
        code: 'locked',
        message: 'Unlock your wallet first.',
      );
    });
    expect(
      () => EmbeddedNode().getInfo(),
      throwsA(
        isA<NodeException>()
            .having((e) => e.message, 'message', 'Unlock your wallet first.'),
      ),
    );
  });

  test('missing native node gives an honest message, not a form', () async {
    // No mock handler at all. The channel has no native side.
    expect(
      () => EmbeddedNode().startNode(),
      throwsA(
        isA<NodeException>().having(
          (e) => e.message,
          'message',
          contains('not available in this build yet'),
        ),
      ),
    );
  });

  test('gate lands on setup, locked and ready from node state', () async {
    for (final entry in {
      'NON_EXISTING': WalletGate.setup,
      'LOCKED': WalletGate.locked,
      'SERVER_ACTIVE': WalletGate.ready,
    }.entries) {
      _mockNode((call) async {
        switch (call.method) {
          case 'startNode':
            return {'state': entry.key};
          case 'getInfo':
            return {'identityPubkey': '02abc', 'chains': []};
          case 'activity':
            return {'items': []};
          default:
            return {'sats': 0, 'peers': [], 'channels': []};
        }
      });
      final controller = AppController();
      await controller.resolveGate();
      expect(controller.gate, entry.value, reason: entry.key);
      expect(controller.gateMessage, isNull);
    }
  });

  testWidgets('first run is create or restore with no pairing fields',
      (tester) async {
    final controller = AppController();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAntTheme(Brightness.dark),
        home: WalletCreateScreen(controller: controller),
      ),
    );
    await tester.pump();
    expect(find.text('Create wallet'), findsOneWidget);
    expect(find.text('Restore from recovery words'), findsOneWidget);
    expect(find.text('Node runs on this phone'), findsOneWidget);
    for (final banned in [
      'macaroon',
      'Macaroon',
      'REST',
      'Pair',
      'pairing',
      'Node connection',
      'Connect your node',
    ]) {
      expect(find.textContaining(banned), findsNothing, reason: banned);
    }
  });

  testWidgets('unlock and settings carry no node setup fields', (tester) async {
    final controller = AppController();
    for (final screen in [
      WalletUnlockScreen(controller: controller),
      SettingsScreen(controller: controller),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAntTheme(Brightness.light),
          home: screen,
        ),
      );
      await tester.pump();
      for (final banned in [
        'macaroon',
        'Macaroon',
        'REST address',
        'Node connection',
        'Connect your node',
        'Continue offline',
      ]) {
        expect(find.textContaining(banned), findsNothing, reason: banned);
      }
    }
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
  });
}
