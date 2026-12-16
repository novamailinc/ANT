/// Settings. Appearance, currency and safety, plus the feature host
/// address and check. Remote config can never change these screens
/// beyond approved copy. Money and seed rows stay native.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../services/feature_host.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';
import 'node_connection_screen.dart';
import 'seed_backup_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _featureUrl;
  bool _checking = false;

  @override
  void initState() {
    super.initState();
    _featureUrl =
        TextEditingController(text: widget.controller.settings.featureHostUrl);
  }

  @override
  void dispose() {
    _featureUrl.dispose();
    super.dispose();
  }

  Future<void> _appearance() async {
    final controller = widget.controller;
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: context.ant.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(pagePad, 24, pagePad, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Appearance',
                style: Theme.of(sheetContext).textTheme.headlineMedium,
              ),
              const SizedBox(height: 16),
              for (final option in [
                ('system', 'System'),
                ('light', 'Light'),
                ('dark', 'Dark'),
              ])
                ListRow(
                  icon: option.$1 == 'dark'
                      ? CupertinoIcons.moon
                      : option.$1 == 'light'
                          ? CupertinoIcons.sun_max
                          : CupertinoIcons.device_phone_portrait,
                  title: option.$2,
                  trailing: controller.settings.themeMode == option.$1
                      ? Icon(
                          CupertinoIcons.checkmark,
                          color: sheetContext.ant.text,
                          size: 22,
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(option.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;
    controller.settings.themeMode = choice;
    await controller.saveSettings();
  }

  Future<void> _toggleBiometric(bool value) async {
    final controller = widget.controller;
    if (value) {
      final available = await controller.secureStore.biometricAvailable();
      if (!available) {
        if (!mounted) return;
        showAntMessage(
          context,
          'No fingerprint is set up on this phone yet',
        );
        return;
      }
      final ok = await controller.secureStore.authenticate(
        'Turn on fingerprint unlock',
        'Confirm it is you',
      );
      if (!ok) return;
    }
    controller.settings.biometricUnlock = value;
    await controller.saveSettings();
  }

  Future<void> _checkFeatures() async {
    final controller = widget.controller;
    controller.settings.featureHostUrl = _featureUrl.text.trim();
    await controller.saveSettings();
    setState(() => _checking = true);
    final updated = await controller.refreshFeatures();
    if (!mounted) return;
    setState(() => _checking = false);
    showAntMessage(
      context,
      updated
          ? 'Features updated. Config v${controller.features.version} verified.'
          : 'No new verified config. Current layout stays.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final colors = context.ant;
        final themeLabel = switch (controller.settings.themeMode) {
          'light' => 'Light',
          'dark' => 'Dark',
          _ => 'System',
        };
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
                        title: 'Settings',
                        subtitle: 'Appearance, currency and safety',
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                  child: AntCard(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                    child: Column(
                      children: [
                        ListRow(
                          icon: CupertinoIcons.eye,
                          title: 'Appearance',
                          subtitle: 'System, light, dark. Now $themeLabel.',
                          showChevron: true,
                          onTap: _appearance,
                        ),
                        const ListRow(
                          icon: CupertinoIcons.chart_bar,
                          title: 'Currency',
                          subtitle: 'USD and NGN',
                        ),
                        ListRow(
                          icon: CupertinoIcons.lock_shield,
                          title: 'Fingerprint unlock',
                          subtitle: controller.settings.biometricUnlock
                              ? 'On'
                              : 'Off',
                          trailing: Switch(
                            value: controller.settings.biometricUnlock,
                            activeColor: colors.primaryText,
                            activeTrackColor: colors.primaryFill,
                            onChanged: _toggleBiometric,
                          ),
                        ),
                        ListRow(
                          icon: CupertinoIcons.shield,
                          title: 'Seed backup',
                          subtitle: controller.settings.seedBackupVerified
                              ? 'Verified on paper'
                              : 'Write your words on paper',
                          showChevron: true,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  SeedBackupScreen(controller: controller),
                            ),
                          ),
                        ),
                        ListRow(
                          icon: CupertinoIcons.antenna_radiowaves_left_right,
                          title: 'Node connection',
                          subtitle: controller.hasNode
                              ? controller.settings.nodeUrl
                              : 'Remote node, encrypted',
                          showChevron: true,
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) =>
                                  NodeConnectionScreen(controller: controller),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                  child: AntCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Feature host',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'New features can appear without an app update. '
                          'Signed config, offline cache, instant kill switch.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Cloudflare config address',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _featureUrl,
                          autocorrect: false,
                          enableSuggestions: false,
                          keyboardType: TextInputType.url,
                          style: TextStyle(color: colors.text, fontSize: 15.5),
                          decoration: const InputDecoration(
                            hintText: defaultFeatureHostUrl,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: SizedBox(
                            width: 230,
                            child: PillButton(
                              label: 'Check for features',
                              busy: _checking,
                              onPressed: _checkFeatures,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        QuietPill(
                          label: controller.features.verified
                              ? 'Config v${controller.features.version} verified'
                              : 'Built in layout active',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
