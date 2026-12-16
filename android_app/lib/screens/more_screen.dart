/// More tab. Advanced and Settings live here, matching the design
/// where both screens keep the More tab selected.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../widgets/common.dart';
import 'advanced_screen.dart';
import 'settings_screen.dart';

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final info = controller.nodeInfo;
        return ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            const ScreenHeader(
              title: 'More',
              subtitle: 'Node, safety and settings',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
              child: AntCard(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                child: Column(
                  children: [
                    ListRow(
                      icon: CupertinoIcons.shield,
                      title: 'Advanced',
                      subtitle: info == null
                          ? 'Node, peers, safety and logs'
                          : '${info.numPeers} peers  ·  '
                              '${info.syncedToChain ? 'Synced' : 'Syncing'}',
                      showChevron: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              AdvancedScreen(controller: controller),
                        ),
                      ),
                    ),
                    ListRow(
                      icon: CupertinoIcons.gear,
                      title: 'Settings',
                      subtitle: 'Appearance, currency and safety',
                      showChevron: true,
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              SettingsScreen(controller: controller),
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
                      'Layout and features update from signed ANT config. '
                      'Money and seed actions always stay native.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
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
        );
      },
    );
  }
}
