/// Wallet creation and restore.
///
/// Recovery words come from the ANT node and are shown once on a
/// secure screen that blocks screenshots. Words are never logged,
/// never sent anywhere except back to the user own node at creation,
/// and a copy is kept only in Keystore encrypted storage when the
/// user asks for seed backup on this phone.
library;

import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../services/node_client.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';
import 'node_connection_screen.dart';

enum _Step { welcome, password, words, confirm, restore }

class WalletCreateScreen extends StatefulWidget {
  const WalletCreateScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<WalletCreateScreen> createState() => _WalletCreateScreenState();
}

class _WalletCreateScreenState extends State<WalletCreateScreen> {
  _Step _step = _Step.welcome;
  bool _restoring = false;
  bool _busy = false;
  String? _error;
  List<String> _words = [];
  final _password = TextEditingController();
  final _passwordAgain = TextEditingController();
  final _restoreWords = TextEditingController();
  final Map<int, TextEditingController> _confirmFields = {};
  List<int> _confirmIndexes = [];

  @override
  void dispose() {
    _password.dispose();
    _passwordAgain.dispose();
    _restoreWords.dispose();
    for (final field in _confirmFields.values) {
      field.dispose();
    }
    widget.controller.secureStore.setSecureScreen(false);
    super.dispose();
  }

  Future<void> _startCreate() async {
    final controller = widget.controller;
    if (!controller.hasNode) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => NodeConnectionScreen(controller: controller),
        ),
      );
      if (!mounted || !controller.hasNode) return;
    }
    setState(() {
      _restoring = false;
      _step = _Step.password;
      _error = null;
    });
  }

  Future<void> _startRestore() async {
    final controller = widget.controller;
    if (!controller.hasNode) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => NodeConnectionScreen(controller: controller),
        ),
      );
      if (!mounted || !controller.hasNode) return;
    }
    setState(() {
      _restoring = true;
      _step = _Step.restore;
      _error = null;
    });
  }

  bool _passwordOk() {
    if (_password.text.length < 8) {
      setState(() => _error = 'Use a password of at least 8 characters.');
      return false;
    }
    if (_password.text != _passwordAgain.text) {
      setState(() => _error = 'Passwords do not match. Try again.');
      return false;
    }
    return true;
  }

  Future<void> _fetchWords() async {
    if (!_passwordOk()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final words = await widget.controller.node!.genSeed();
      await widget.controller.secureStore.setSecureScreen(true);
      if (!mounted) return;
      setState(() {
        _words = words;
        _step = _Step.words;
      });
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toConfirm() {
    final random = Random.secure();
    final indexes = <int>{};
    while (indexes.length < 3) {
      indexes.add(random.nextInt(24));
    }
    _confirmIndexes = indexes.toList()..sort();
    for (final index in _confirmIndexes) {
      _confirmFields[index] = TextEditingController();
    }
    setState(() {
      _step = _Step.confirm;
      _error = null;
    });
  }

  Future<void> _finishCreate() async {
    for (final index in _confirmIndexes) {
      final typed = _confirmFields[index]!.text.trim().toLowerCase();
      if (typed != _words[index]) {
        setState(
          () => _error = 'Word ${index + 1} does not match. '
              'Check your paper copy.',
        );
        return;
      }
    }
    await _initWallet(_words);
  }

  Future<void> _finishRestore() async {
    if (!_passwordOk()) return;
    final words = _restoreWords.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((word) => word.isNotEmpty)
        .toList();
    if (words.length != 24) {
      setState(
        () => _error = 'Enter all 24 recovery words, in order, '
            'separated by spaces.',
      );
      return;
    }
    await widget.controller.secureStore.setSecureScreen(true);
    _words = words;
    await _initWallet(words);
  }

  Future<void> _initWallet(List<String> words) async {
    final controller = widget.controller;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await controller.node!.initWallet(_password.text, words);
      await controller.secureStore.storeSeed(words);
      controller.settings.seedBackupVerified = !_restoring;
      await controller.saveSettings();
      await controller.secureStore.setSecureScreen(false);
      _words = [];
      _password.clear();
      _passwordAgain.clear();
      _restoreWords.clear();
      await controller.resolveGate();
      await controller.refreshNode();
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 48),
          children: [
            switch (_step) {
              _Step.welcome => _welcome(context),
              _Step.password => _passwordStep(context),
              _Step.words => _wordsStep(context),
              _Step.confirm => _confirmStep(context),
              _Step.restore => _restoreStep(context),
            },
          ],
        ),
      ),
    );
  }

  Widget _welcome(BuildContext context) {
    final colors = context.ant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(pagePad, 48, pagePad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 96,
            height: 96,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primaryFill,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Text(
              'A',
              style: TextStyle(
                color: colors.primaryText,
                fontSize: 54,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text('ANT', style: Theme.of(context).textTheme.headlineLarge),
          const SizedBox(height: 8),
          Text(
            'Bitcoin on AETHER. Your wallet, your node, your keys.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 28),
          AntCard(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            child: Column(
              children: [
                ListRow(
                  icon: CupertinoIcons.antenna_radiowaves_left_right,
                  title: 'Connect your node',
                  subtitle: widget.controller.hasNode
                      ? widget.controller.settings.nodeUrl
                      : 'Your ANT node on desktop or server',
                  showChevron: true,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          NodeConnectionScreen(controller: widget.controller),
                    ),
                  ),
                ),
                ListRow(
                  icon: CupertinoIcons.shield,
                  title: 'Seed stays yours',
                  subtitle: 'Recovery words show once, on paper only',
                ),
              ],
            ),
          ),
          const SizedBox(height: 26),
          PillButton(label: 'Create wallet', onPressed: _startCreate),
          const SizedBox(height: 14),
          PillButton(
            label: 'Restore from recovery words',
            primary: false,
            onPressed: _startRestore,
          ),
        ],
      ),
    );
  }

  Widget _passwordFields(BuildContext context) {
    final colors = context.ant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AntCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Wallet password', style: Theme.of(context).textTheme.labelLarge),
              TextField(
                controller: _password,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                style: TextStyle(color: colors.text, fontSize: 18),
                decoration: const InputDecoration(hintText: 'At least 8 characters'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        AntCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Password again', style: Theme.of(context).textTheme.labelLarge),
              TextField(
                controller: _passwordAgain,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                style: TextStyle(color: colors.text, fontSize: 18),
                decoration: const InputDecoration(hintText: 'Same password'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _passwordStep(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScreenHeader(
          title: 'Create wallet',
          subtitle: 'Set the password that unlocks your wallet',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
          child: _passwordFields(context),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
            child: ErrorState(message: _error!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 22, pagePad, 0),
          child: PillButton(
            label: 'Show recovery words',
            busy: _busy,
            onPressed: _fetchWords,
          ),
        ),
      ],
    );
  }

  Widget _wordsStep(BuildContext context) {
    final colors = context.ant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScreenHeader(
          title: 'Recovery words',
          subtitle: 'Write on paper. Never photograph.',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
          child: AntCard(
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisExtent: 44,
                crossAxisSpacing: 8,
              ),
              itemCount: _words.length,
              itemBuilder: (context, index) => Row(
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${index + 1}.',
                      style: TextStyle(color: colors.quiet, fontSize: 14),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      _words[index],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
          child: AntCard(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            child: const ListRow(
              icon: CupertinoIcons.shield,
              title: 'Anyone with these words controls the Bitcoin.',
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
            child: ErrorState(message: _error!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 22, pagePad, 0),
          child: PillButton(label: 'I wrote them down', onPressed: _toConfirm),
        ),
      ],
    );
  }

  Widget _confirmStep(BuildContext context) {
    final colors = context.ant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScreenHeader(
          title: 'Confirm your words',
          subtitle: 'Type these words from your paper copy',
        ),
        for (final index in _confirmIndexes)
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePad, 14, pagePad, 0),
            child: AntCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Word ${index + 1}',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  TextField(
                    controller: _confirmFields[index],
                    autocorrect: false,
                    enableSuggestions: false,
                    style: TextStyle(
                      color: colors.text,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: const InputDecoration(hintText: 'Type the word'),
                  ),
                ],
              ),
            ),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
            child: ErrorState(message: _error!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 22, pagePad, 0),
          child: PillButton(
            label: 'Create wallet',
            busy: _busy,
            onPressed: _finishCreate,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 12, pagePad, 0),
          child: PillButton(
            label: 'See the words again',
            primary: false,
            onPressed: () => setState(() => _step = _Step.words),
          ),
        ),
      ],
    );
  }

  Widget _restoreStep(BuildContext context) {
    final colors = context.ant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ScreenHeader(
          title: 'Restore wallet',
          subtitle: 'Your 24 recovery words, in order',
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
          child: AntCard(
            child: TextField(
              controller: _restoreWords,
              maxLines: 5,
              autocorrect: false,
              enableSuggestions: false,
              style: TextStyle(color: colors.text, fontSize: 17, height: 1.5),
              decoration: const InputDecoration(
                hintText: 'word1 word2 word3 ...',
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
          child: _passwordFields(context),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
            child: ErrorState(message: _error!),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 22, pagePad, 0),
          child: PillButton(
            label: 'Restore wallet',
            busy: _busy,
            onPressed: _finishRestore,
          ),
        ),
      ],
    );
  }
}
