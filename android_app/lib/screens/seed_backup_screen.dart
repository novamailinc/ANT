/// Seed backup. Words show only after a biometric or password check,
/// on a secure screen that blocks screenshots. Words are never logged.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';

class SeedBackupScreen extends StatefulWidget {
  const SeedBackupScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SeedBackupScreen> createState() => _SeedBackupScreenState();
}

class _SeedBackupScreenState extends State<SeedBackupScreen> {
  List<String>? _words;
  bool _busy = false;
  String? _error;
  bool _hasSeed = false;

  @override
  void initState() {
    super.initState();
    widget.controller.secureStore.hasSeed().then((value) {
      if (mounted) setState(() => _hasSeed = value);
    });
  }

  @override
  void dispose() {
    widget.controller.secureStore.setSecureScreen(false);
    super.dispose();
  }

  Future<void> _reveal() async {
    final controller = widget.controller;
    setState(() {
      _busy = true;
      _error = null;
    });
    final available = await controller.secureStore.biometricAvailable();
    if (available) {
      final ok = await controller.secureStore.authenticate(
        'Show recovery words',
        'Confirm it is you',
      );
      if (!ok) {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = 'Biometric check did not pass. Words stay hidden.';
          });
        }
        return;
      }
    }
    await controller.secureStore.setSecureScreen(true);
    final words = await controller.secureStore.readSeed();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _words = words;
      if (words == null) {
        _error = 'No seed copy is stored on this phone. '
            'Your paper copy is the backup.';
      }
    });
  }

  Future<void> _hide() async {
    await widget.controller.secureStore.setSecureScreen(false);
    if (mounted) setState(() => _words = null);
  }

  Future<void> _markVerified() async {
    widget.controller.settings.seedBackupVerified = true;
    await widget.controller.saveSettings();
    await _hide();
    if (!mounted) return;
    showAntMessage(context, 'Seed backup verified on paper');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ant;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 48),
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
                    title: 'Seed backup',
                    subtitle: 'Write on paper. Never photograph.',
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
              child: AntCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                child: ListRow(
                  icon: CupertinoIcons.shield,
                  title: widget.controller.settings.seedBackupVerified
                      ? 'Verified on paper'
                      : 'Not verified yet',
                  subtitle: _hasSeed
                      ? 'A copy is stored encrypted on this phone'
                      : 'No copy stored on this phone',
                ),
              ),
            ),
            if (_words != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
                child: AntCard(
                  child: GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisExtent: 44,
                      crossAxisSpacing: 8,
                    ),
                    itemCount: _words!.length,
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
                            _words![index],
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
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
                child: ErrorState(message: _error!),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 22, pagePad, 0),
              child: _words == null
                  ? PillButton(
                      label: 'Show recovery words',
                      busy: _busy,
                      onPressed: _hasSeed ? _reveal : null,
                    )
                  : Column(
                      children: [
                        PillButton(
                          label: 'I verified my paper copy',
                          onPressed: _markVerified,
                        ),
                        const SizedBox(height: 12),
                        PillButton(
                          label: 'Hide words',
                          primary: false,
                          onPressed: _hide,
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
