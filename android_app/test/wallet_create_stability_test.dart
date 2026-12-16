/// Regression test for wallet create stability on Android.
/// Controller notifications (price, features, node refresh) rebuild
/// the app shell. They must never wipe the password fields, the
/// recovery words, or typed confirm words during setup, and Create
/// wallet must run exactly once. Dummy words only.
import 'package:ant_android/app.dart';
import 'package:ant_android/core/app_controller.dart';
import 'package:ant_android/services/embedded_node.dart';
import 'package:ant_android/services/secure_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeNode extends EmbeddedNode {
  int genCalls = 0;
  int initCalls = 0;
  bool created = false;

  @override
  Future<String> startNode() async => created ? 'SERVER_ACTIVE' : 'NON_EXISTING';

  @override
  Future<List<String>> genSeed() async {
    genCalls++;
    return List.generate(24, (i) => 'dummy${i + 1}');
  }

  @override
  Future<void> initWallet(String password, List<String> words) async {
    initCalls++;
    created = true;
  }

  @override
  Future<NodeInfo> getInfo() async => const NodeInfo(
        identityPubkey: '02aa',
        alias: 'test',
        blockHeight: 1,
        syncedToChain: true,
        numPeers: 0,
        numActiveChannels: 0,
        chains: ['bitcoin'],
      );

  @override
  Future<int> walletBalanceSats() async => 0;

  @override
  Future<int> channelBalanceSats() async => 0;

  @override
  Future<List<ChannelInfo>> channels() async => [];

  @override
  Future<List<PeerInfo>> peers() async => [];

  @override
  Future<List<ActivityItem>> activity() async => [];

  @override
  Future<bool> watchtowerRegistered() async => false;

  @override
  Future<bool> channelBackupAvailable() async => false;
}

class FakeSecureStore extends SecureStore {
  @override
  Future<void> setSecureScreen(bool enabled) async {}

  @override
  Future<void> storeSeed(List<String> words) async {}
}

class TestController extends AppController {
  TestController({required super.node, required super.secureStore});

  void poke() => notifyListeners();
}

void main() {
  testWidgets('notifications during create never wipe the form',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final node = FakeNode();
    final controller = TestController(node: node, secureStore: FakeSecureStore());
    controller.gate = WalletGate.setup;

    await tester.pumpWidget(AntApp(controller: controller));
    await tester.pump();
    await tester.tap(find.text('Create wallet'));
    await tester.pump();

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(2));
    await tester.enterText(fields.at(0), 'dummy password 123');
    await tester.enterText(fields.at(1), 'dummy password 123');

    for (var i = 0; i < 4; i++) {
      controller.poke();
      await tester.pump();
    }
    final after = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(after[0].controller!.text, 'dummy password 123');
    expect(after[1].controller!.text, 'dummy password 123');

    await tester.tap(find.text('Show recovery words'));
    await tester.pump();
    await tester.pump();
    expect(node.genCalls, 1);
    expect(find.text('Recovery words'), findsOneWidget);

    controller.poke();
    await tester.pump();
    expect(find.text('dummy1'), findsOneWidget);

    await tester.tap(find.text('I wrote them down'));
    await tester.pump();
    expect(find.text('Confirm your words'), findsOneWidget);

    // Type each confirm word from its Word N label.
    final labels = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .where((t) => RegExp(r'^Word \d+$').hasMatch(t))
        .toList();
    expect(labels.length, 3);
    final confirmFields = find.byType(TextField);
    for (var i = 0; i < 3; i++) {
      final n = int.parse(labels[i].split(' ')[1]);
      await tester.enterText(confirmFields.at(i), 'dummy$n');
    }

    // Back to the words and forward again. Typed words must survive.
    await tester.tap(find.text('See the words again'));
    await tester.pump();
    controller.poke();
    await tester.pump();
    await tester.tap(find.text('I wrote them down'));
    await tester.pump();
    final kept = tester.widgetList<TextField>(find.byType(TextField)).toList();
    for (var i = 0; i < 3; i++) {
      final n = int.parse(labels[i].split(' ')[1]);
      expect(kept[i].controller!.text, 'dummy$n');
    }
    expect(node.genCalls, 1, reason: 'words are never regenerated');

    await tester.tap(find.text('Create wallet'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(node.initCalls, 1);
  });
}
