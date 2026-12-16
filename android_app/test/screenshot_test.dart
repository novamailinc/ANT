/// Screenshot proof. Renders Home, Receive, Channels and Advanced
/// in dark and
/// light at phone size and writes real PNG files to
/// build/screenshots. CI uploads those PNG files as artifacts and
/// attaches them to the release, so the shipped look is proven from
/// the same code that builds the APK. Sample values only. No node,
/// no network, no real money anywhere in this file.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:ant_android/core/app_controller.dart';
import 'package:ant_android/screens/advanced_screen.dart';
import 'package:ant_android/screens/channels_screen.dart';
import 'package:ant_android/screens/home_screen.dart';
import 'package:ant_android/screens/receive_screen.dart';
import 'package:ant_android/services/embedded_node.dart';
import 'package:ant_android/services/price_service.dart';
import 'package:ant_android/theme/ant_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _loadFonts() async {
  Future<void> load(String family, Future<ByteData> data) async {
    try {
      final loader = FontLoader(family)..addFont(data);
      await loader.load();
    } catch (_) {
      // A missing font falls back quietly. The screenshot still proves
      // layout, colour and content.
    }
  }

  await load(
    'MaterialIcons',
    rootBundle.load('fonts/MaterialIcons-Regular.otf'),
  );
  await load(
    'packages/cupertino_icons/CupertinoIcons',
    rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf'),
  );

  final roots = <String>[
    if (Platform.environment['FLUTTER_ROOT'] != null)
      Platform.environment['FLUTTER_ROOT']!,
    File(Platform.resolvedExecutable).parent.parent.parent.parent.path,
    File(Platform.resolvedExecutable).parent.parent.parent.path,
  ];
  for (final root in roots) {
    final dir = Directory(
      '$root/bin/cache/dart-sdk/bin/resources/devtools/assets/fonts/Roboto',
    );
    if (!dir.existsSync()) continue;
    final loader = FontLoader('Roboto');
    var added = false;
    for (final name in [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
      'Roboto-Black.ttf',
    ]) {
      final file = File('${dir.path}/$name');
      if (!file.existsSync()) continue;
      loader.addFont(
        file.readAsBytes().then(
              (bytes) => ByteData.view(Uint8List.fromList(bytes).buffer),
            ),
      );
      added = true;
    }
    if (added) {
      await loader.load();
      return;
    }
  }
}

AppController _seededController() {
  final controller = AppController();
  controller.gate = WalletGate.ready;
  controller.walletSats = 250000;
  controller.channelSats = 1000000;
  controller.price = BtcPrice(
    usd: 97000,
    ngn: 145500000,
    change24hUsd: 1.2,
    fetchedAt: DateTime.now(),
    fromCache: false,
  );
  controller.nodeInfo = const NodeInfo(
    identityPubkey:
        '027e52a55c73d36adcc2e3c7cbc788d4f67effe4cf2d8d104ae2b67b31bcbcd181',
    alias: 'ANT',
    blockHeight: 900000,
    syncedToChain: true,
    numPeers: 1,
    numActiveChannels: 1,
    chains: ['bitcoin mainnet'],
    batteryPercent: 82,
    dataBytes: 48 * 1024 * 1024,
  );
  controller.watchtowerOn = true;
  controller.backupReady = true;
  controller.peers = const [
    PeerInfo(
      pubkey:
          '03a8f1c2d3e4f5061728394a5b6c7d8e9f0a1b2c3d4e5f60718293a4b5c6d7e8f90',
      address: '',
    ),
  ];
  controller.channels = const [
    ChannelInfo(
      remotePubkey:
          '03a8f1c2d3e4f5061728394a5b6c7d8e9f0a1b2c3d4e5f60718293a4b5c6d7e8f90',
      channelPoint: 'sample:0',
      capacitySats: 1000000,
      localSats: 750000,
      remoteSats: 250000,
      active: true,
    ),
  ];
  controller.activityItems = [
    ActivityItem(
      title: 'Received Bitcoin',
      amountSats: 250000,
      time: DateTime.now(),
      status: 'Confirmed',
      isChannelEvent: false,
    ),
  ];
  return controller;
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    // Advanced reads node logs over the platform channel. Sample
    // lines only, no node and no secrets.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('store.novamail.ant/node'),
      (call) async {
        if (call.method == 'nodeLogs') {
          return {
            'lines': [
              'node started on this phone',
              'peer connected',
              'wallet synced to chain',
            ],
          };
        }
        return null;
      },
    );
  });

  final screens = <String, Widget Function(AppController)>{
    'home': (controller) => Scaffold(
          body: SafeArea(
            child: HomeScreen(
              controller: controller,
              onSend: () {},
              onReceive: () {},
              onOpenTab: (_) {},
              onOpenScreen: (_) {},
            ),
          ),
        ),
    'receive': (controller) => ReceiveScreen(
          controller: controller,
          fixedAddress: 'bc1qantandroidsampleaddress000000000000000',
        ),
    'channels': (controller) => Scaffold(
          body: SafeArea(child: ChannelsScreen(controller: controller)),
        ),
    'advanced': (controller) => AdvancedScreen(controller: controller),
  };

  for (final brightness in [Brightness.dark, Brightness.light]) {
    for (final entry in screens.entries) {
      final mode = brightness == Brightness.dark ? 'dark' : 'light';
      testWidgets('screenshot ${entry.key} $mode', (tester) async {
        tester.view.physicalSize = const Size(780, 1688);
        tester.view.devicePixelRatio = 2;
        addTearDown(tester.view.reset);

        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildAntTheme(brightness),
            home: RepaintBoundary(
              key: boundaryKey,
              child: entry.value(_seededController()),
            ),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        expect(find.byType(MaterialApp), findsOneWidget);

        final boundary = boundaryKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final bytes = await tester.runAsync<Uint8List?>(() async {
          final image = await boundary.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          return data?.buffer.asUint8List();
        });
        expect(bytes, isNotNull);
        expect(bytes!.length, greaterThan(10000));

        final dir = Directory('build/screenshots');
        await tester.runAsync(() async {
          await dir.create(recursive: true);
          await File('${dir.path}/ant_${entry.key}_$mode.png')
              .writeAsBytes(bytes);
        });
      });
    }
  }
}
