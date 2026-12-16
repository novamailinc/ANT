/// App shell. Wallet gate first, then the floating tab bar:
/// Home, Activity, Channels, Addresses, More.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'core/app_controller.dart';
import 'screens/activity_screen.dart';
import 'screens/addresses_screen.dart';
import 'screens/advanced_screen.dart';
import 'screens/channels_screen.dart';
import 'screens/home_screen.dart';
import 'screens/more_screen.dart';
import 'screens/receive_screen.dart';
import 'screens/send_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/wallet_create_screen.dart';
import 'screens/wallet_unlock_screen.dart';
import 'theme/ant_theme.dart';
import 'widgets/common.dart';

class AntApp extends StatefulWidget {
  const AntApp({super.key, required this.controller});

  final AppController controller;

  @override
  State<AntApp> createState() => _AntAppState();
}

class _AntAppState extends State<AntApp> {
  int _tab = 0;
  bool _wasReady = false;
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();

  ThemeMode get _themeMode {
    switch (widget.controller.settings.themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        // Unlock always lands on Home, never on the tab that was
        // open before the wallet locked.
        final ready = widget.controller.gate == WalletGate.ready;
        if (ready && !_wasReady && _tab != 0) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _tab = 0);
          });
        }
        _wasReady = ready;
        return MaterialApp(
          title: 'ANT',
          debugShowCheckedModeBanner: false,
          theme: buildAntTheme(Brightness.light),
          darkTheme: buildAntTheme(Brightness.dark),
          themeMode: _themeMode,
          navigatorKey: _navigatorKey,
          home: _home(),
        );
      },
    );
  }

  Widget _home() {
    final controller = widget.controller;
    switch (controller.gate) {
      case WalletGate.loading:
        return const Scaffold(
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pagePad, 80, pagePad, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonCard(height: 96),
                  SizedBox(height: 18),
                  SkeletonCard(height: 150),
                  SizedBox(height: 18),
                  SkeletonCard(height: 150),
                ],
              ),
            ),
          ),
        );
      case WalletGate.setup:
        return WalletCreateScreen(
          key: const ValueKey('wallet-create'),
          controller: controller,
        );
      case WalletGate.locked:
        return WalletUnlockScreen(
          key: const ValueKey('wallet-unlock'),
          controller: controller,
        );
      case WalletGate.ready:
        return _shell();
    }
  }

  Widget _shell() {
    final controller = widget.controller;
    final pages = <Widget>[
      HomeScreen(
        controller: controller,
        onSend: () => _push(SendScreen(controller: controller)),
        onReceive: () => _push(ReceiveScreen(controller: controller)),
        onOpenTab: (index) => setState(() => _tab = index),
        onOpenScreen: _openNamedScreen,
      ),
      ActivityScreen(controller: controller),
      ChannelsScreen(controller: controller),
      AddressesScreen(controller: controller),
      MoreScreen(controller: controller),
    ];
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: IndexedStack(index: _tab, children: pages),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: FloatingTabBar(
          index: _tab,
          onChanged: (index) => setState(() => _tab = index),
          items: const [
            TabItem(CupertinoIcons.house, 'Home'),
            TabItem(CupertinoIcons.chart_bar, 'Activity'),
            TabItem(CupertinoIcons.link, 'Channels'),
            TabItem(CupertinoIcons.creditcard, 'Addresses'),
            TabItem(CupertinoIcons.ellipsis, 'More'),
          ],
        ),
      ),
    );
  }

  void _push(Widget screen) {
    _navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => screen));
  }

  /// Feature cards may trigger approved native actions only. An
  /// action opens a native screen and nothing more. Amounts, fees,
  /// addresses and confirmations stay native and reviewed.
  void _openNamedScreen(String action) {
    final controller = widget.controller;
    switch (action) {
      case 'openSend':
        _push(SendScreen(controller: controller));
      case 'openReceive':
        _push(ReceiveScreen(controller: controller));
      case 'openActivity':
        setState(() => _tab = 1);
      case 'openChannels':
        setState(() => _tab = 2);
      case 'openAddresses':
        setState(() => _tab = 3);
      case 'openAdvanced':
      case 'openHelp':
        _push(AdvancedScreen(controller: controller));
      case 'openSettings':
        _push(SettingsScreen(controller: controller));
    }
  }
}
