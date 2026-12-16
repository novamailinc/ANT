/// Node connection settings. The phone works with an ANT node the
/// user controls. Address, certificate trust and the admin macaroon
/// are set here. The macaroon is stored encrypted in the Keystore.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../services/node_client.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';

class NodeConnectionScreen extends StatefulWidget {
  const NodeConnectionScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<NodeConnectionScreen> createState() => _NodeConnectionScreenState();
}

class _NodeConnectionScreenState extends State<NodeConnectionScreen> {
  late final TextEditingController _url;
  final TextEditingController _macaroon = TextEditingController();
  late bool _trustCertificate;
  bool _busy = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _url = TextEditingController(text: widget.controller.settings.nodeUrl);
    _trustCertificate = widget.controller.settings.trustNodeCertificate;
  }

  @override
  void dispose() {
    _url.dispose();
    _macaroon.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    final controller = widget.controller;
    var url = _url.text.trim();
    if (url.endsWith('/')) url = url.substring(0, url.length - 1);
    if (url.isNotEmpty && !url.startsWith('https://') && !url.startsWith('http://')) {
      url = 'https://$url';
    }
    setState(() {
      _busy = true;
      _status = null;
    });
    controller.settings.nodeUrl = url;
    controller.settings.trustNodeCertificate = _trustCertificate;
    await controller.saveSettings();
    if (_macaroon.text.trim().isNotEmpty) {
      await controller.saveMacaroon(_macaroon.text);
      _macaroon.clear();
    }
    if (url.isEmpty) {
      setState(() {
        _busy = false;
        _status = 'Node address cleared.';
      });
      return;
    }
    try {
      final state = await controller.node!.walletState();
      await controller.resolveGate();
      if (!mounted) return;
      setState(() {
        _status = switch (state) {
          'NON_EXISTING' => 'Node reached. No wallet yet. Create one next.',
          'LOCKED' => 'Node reached. Wallet is locked.',
          _ => 'Node reached and wallet is open.',
        };
      });
      await controller.refreshNode();
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() => _status = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ant;
    final controller = widget.controller;
    final plainHttp = _url.text.trim().startsWith('http://');
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 60),
          children: [
            Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 12, top: 18),
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: const Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(CupertinoIcons.chevron_left, size: 26),
                    ),
                  ),
                ),
                const Expanded(
                  child: ScreenHeader(
                    title: 'Node connection',
                    subtitle: 'Remote node, encrypted link',
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
              child: AntCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Node address', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _url,
                      autocorrect: false,
                      enableSuggestions: false,
                      keyboardType: TextInputType.url,
                      style: TextStyle(
                        color: colors.text,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: const InputDecoration(
                        hintText: 'https://your node address:18080',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'The REST address of your ANT node. On your own '
                      'network or tailnet this stays private to you.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    if (plainHttp) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Plain http is not encrypted. Use it only on a '
                        'network you fully control.',
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
              child: AntCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Trust node certificate',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'ANT nodes use a self signed certificate. '
                            'Turn this on only for your own node at the '
                            'address above.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _trustCertificate,
                      activeColor: colors.primaryText,
                      activeTrackColor: colors.primaryFill,
                      onChanged: (value) =>
                          setState(() => _trustCertificate = value),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
              child: AntCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Admin macaroon',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _macaroon,
                      autocorrect: false,
                      enableSuggestions: false,
                      maxLines: 2,
                      style: TextStyle(color: colors.text, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: controller.hasMacaroon
                            ? 'Saved securely. Paste to replace.'
                            : 'Paste the hex macaroon from your node',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Find admin.macaroon in your node data folder. '
                      'It is stored encrypted on this phone and sent '
                      'only to your node.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
            ),
            if (_status != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
                child: AntCard(
                  child: Text(
                    _status!,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 22, pagePad, 0),
              child: PillButton(
                label: 'Save and test connection',
                busy: _busy,
                onPressed: _saveAndTest,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
