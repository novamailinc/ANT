/// Wallet unlock. Password goes to the user own node only.
/// Fingerprint unlock, when on, releases the password copy held in
/// Keystore encrypted storage after the biometric check passes.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../services/node_client.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';
import 'node_connection_screen.dart';

class WalletUnlockScreen extends StatefulWidget {
  const WalletUnlockScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<WalletUnlockScreen> createState() => _WalletUnlockScreenState();
}

class _WalletUnlockScreenState extends State<WalletUnlockScreen> {
  final _password = TextEditingController();
  bool _showPassword = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _unlockWith(String password) async {
    final controller = widget.controller;
    if (controller.node == null) {
      setState(() => _error = 'Connect your node first.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await controller.node!.unlockWallet(password);
      if (controller.settings.biometricUnlock) {
        await controller.secureStore.storeSecret('wallet_password', password);
      }
      _password.clear();
      await controller.resolveGate();
      await controller.refreshNode();
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlock() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your wallet password.');
      return;
    }
    await _unlockWith(_password.text);
  }

  Future<void> _fingerprint() async {
    final controller = widget.controller;
    final ok = await controller.secureStore.authenticate(
      'Unlock ANT',
      'Confirm it is you',
    );
    if (!ok || !mounted) return;
    final saved = await controller.secureStore.readSecret('wallet_password');
    if (saved == null || saved.isEmpty) {
      if (!mounted) return;
      setState(
        () => _error = 'Unlock with your password once. '
            'Fingerprint unlock works after that.',
      );
      return;
    }
    await _unlockWith(saved);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ant;
    final controller = widget.controller;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 48),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 64, pagePad, 0),
              child: Column(
                children: [
                  Container(
                    width: 110,
                    height: 110,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.primaryFill,
                      borderRadius: BorderRadius.circular(32),
                    ),
                    child: Text(
                      'A',
                      style: TextStyle(
                        color: colors.primaryText,
                        fontSize: 62,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'Welcome back',
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Unlock your ANT wallet',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 36, pagePad, 0),
              child: AntCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Password', style: Theme.of(context).textTheme.labelLarge),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _password,
                            obscureText: !_showPassword,
                            autocorrect: false,
                            enableSuggestions: false,
                            style: TextStyle(color: colors.text, fontSize: 18),
                            decoration: const InputDecoration(
                              hintText: 'Wallet password',
                            ),
                            onSubmitted: (_) => _unlock(),
                          ),
                        ),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _showPassword = !_showPassword),
                          child: Icon(
                            _showPassword
                                ? CupertinoIcons.eye_slash
                                : CupertinoIcons.eye,
                            color: colors.quiet,
                            size: 26,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (_error != null || controller.gateMessage != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
                child: ErrorState(message: _error ?? controller.gateMessage!),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 22, pagePad, 0),
              child: PillButton(label: 'Unlock', busy: _busy, onPressed: _unlock),
            ),
            if (controller.settings.biometricUnlock)
              Padding(
                padding: const EdgeInsets.only(top: 30),
                child: GestureDetector(
                  onTap: _fingerprint,
                  child: Column(
                    children: [
                      Icon(
                        CupertinoIcons.lock_shield,
                        color: colors.text,
                        size: 46,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Use fingerprint',
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 30, pagePad, 0),
              child: Row(
                children: [
                  Expanded(
                    child: PillButton(
                      label: 'Node connection',
                      primary: false,
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              NodeConnectionScreen(controller: controller),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: PillButton(
                      label: 'Continue offline',
                      primary: false,
                      onPressed: controller.enterOffline,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
