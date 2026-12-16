/// Startup diagnostics. Exact node start reason, device facts and
/// scrubbed log lines, with one copy button. Safe to send for
/// support. Seed words, password and credentials are removed by
/// the native side and again before display.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_controller.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';

class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  String? _text;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final text = await widget.controller.diagnosticsText();
    if (!mounted) return;
    setState(() {
      _text = text;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ant;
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
                    title: 'Diagnostics',
                    subtitle: 'Exact node start reason, safe to copy',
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
                    Text(
                      'This report holds no recovery words, no '
                      'password and no credential. You can copy it '
                      'and send it for support.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    if (_loading)
                      const SkeletonCard(height: 160)
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 460),
                        child: SingleChildScrollView(
                          child: SelectableText(
                            _text ?? 'No diagnostics yet.',
                            style: TextStyle(
                              color: colors.quiet,
                              fontSize: 12.5,
                              height: 1.45,
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
              child: PillButton(
                label: 'Copy diagnostics',
                busy: _loading,
                onPressed: _text == null
                    ? null
                    : () async {
                        await Clipboard.setData(
                          ClipboardData(text: _text!),
                        );
                        if (!context.mounted) return;
                        showAntMessage(context, 'Diagnostics copied');
                      },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 14, pagePad, 0),
              child: PillButton(
                label: 'Try starting the node again',
                primary: false,
                busy: widget.controller.nodeStarting,
                onPressed: () async {
                  await widget.controller.resolveGate();
                  await _load();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
