/// Advanced. Node, peers, safety and logs, plus the feature host
/// state. Values come from the node. Unknown values say so.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../widgets/common.dart';

class AdvancedScreen extends StatelessWidget {
  const AdvancedScreen({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final info = controller.nodeInfo;
        final features = controller.features;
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
                        title: 'Advanced',
                        subtitle: 'Node, peers, safety and logs',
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
                          icon: CupertinoIcons.shield,
                          title: 'Node identity',
                          subtitle: info == null || info.identityPubkey.isEmpty
                              ? 'Waiting for your node'
                              : shortenMiddle(info.identityPubkey,
                                  head: 8, tail: 5),
                          showChevron: info != null,
                          onTap: info == null
                              ? null
                              : () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: info.identityPubkey),
                                  );
                                  if (!context.mounted) return;
                                  showAntMessage(
                                      context, 'Node identity copied');
                                },
                        ),
                        ListRow(
                          icon: CupertinoIcons.link,
                          title: 'Peers',
                          subtitle: info == null
                              ? 'Waiting for your node'
                              : '${info.numPeers} connected',
                        ),
                        ListRow(
                          icon: CupertinoIcons.chart_bar,
                          title: 'Block height',
                          subtitle: info == null
                              ? 'Waiting for your node'
                              : '${groupThousands('${info.blockHeight}')}'
                                  '  ·  ${info.syncedToChain ? 'Synced' : 'Syncing'}',
                        ),
                        ListRow(
                          icon: CupertinoIcons.eye,
                          title: 'Watchtower',
                          subtitle: controller.watchtowerOn
                              ? 'Registered'
                              : 'Not registered yet',
                        ),
                        ListRow(
                          icon: CupertinoIcons.doc_on_doc,
                          title: 'Channel backup',
                          subtitle: controller.backupReady
                              ? 'Available from your node'
                              : 'No channels to back up yet',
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
                          'Layout and features update from signed ANT '
                          'config. Money and seed actions always stay native.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 16),
                        QuietPill(
                          label: features.verified
                              ? 'Config v${features.version} verified'
                              : 'Built in layout active',
                        ),
                        if (features.killSwitch) ...[
                          const SizedBox(height: 12),
                          Text(
                            'Remote features are switched off by the '
                            'kill switch. Your wallet works as normal.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                  child: PillButton(
                    label: 'Refresh node state',
                    primary: false,
                    busy: controller.nodeLoading,
                    onPressed: controller.refreshNode,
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
