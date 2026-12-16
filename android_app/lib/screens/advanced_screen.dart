/// Advanced. Embedded node identity, sync, battery, data,
/// watchtower, backup and logs, plus the feature host state. This
/// is the only screen that shows node logs. Values come from the
/// node on this phone. Unknown values say so plainly. Nothing here
/// asks for an address or a credential, ever.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../services/embedded_node.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';
import 'diagnostics_screen.dart';

class AdvancedScreen extends StatefulWidget {
  const AdvancedScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<AdvancedScreen> createState() => _AdvancedScreenState();
}

class _AdvancedScreenState extends State<AdvancedScreen> {
  List<String>? _logs;
  String? _logsError;
  bool _logsLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() {
      _logsLoading = true;
      _logsError = null;
    });
    try {
      final lines = await widget.controller.node.nodeLogs();
      if (!mounted) return;
      setState(() => _logs = lines);
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() => _logsError = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _logsError = 'Logs are not available right now.');
    } finally {
      if (mounted) setState(() => _logsLoading = false);
    }
  }

  String _syncLabel(NodeInfo? info) {
    if (info == null) return 'Waiting for the node on this phone';
    final height = groupThousands('${info.blockHeight}');
    if (info.syncedToChain) return 'Synced  ·  block $height';
    final progress = info.syncProgress;
    if (progress != null && progress > 0 && progress < 1) {
      return 'Syncing ${(progress * 100).round()}%  ·  block $height';
    }
    return 'Syncing  ·  block $height';
  }

  String _dataLabel(NodeInfo? info) {
    final bytes = info?.dataBytes;
    if (bytes == null) return 'Not reported yet';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).round()} KB on this phone';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB on this phone';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB '
        'on this phone';
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final info = controller.nodeInfo;
        final features = controller.features;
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
                        title: 'Advanced',
                        subtitle: 'Node on this phone, safety and logs',
                      ),
                    ),
                  ],
                ),
                if (controller.nodeError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                    child: ErrorState(message: controller.nodeError!),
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
                              ? 'Waiting for the node on this phone'
                              : shortenMiddle(info.identityPubkey,
                                  head: 8, tail: 5),
                          showChevron:
                              info != null && info.identityPubkey.isNotEmpty,
                          onTap: info == null || info.identityPubkey.isEmpty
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
                          icon: CupertinoIcons.arrow_2_circlepath,
                          title: 'Sync',
                          subtitle: _syncLabel(info),
                        ),
                        ListRow(
                          icon: CupertinoIcons.link,
                          title: 'Peers',
                          subtitle: info == null
                              ? 'Waiting for the node on this phone'
                              : '${info.numPeers} connected',
                        ),
                        ListRow(
                          icon: CupertinoIcons.battery_100,
                          title: 'Battery',
                          subtitle: info?.batteryPercent == null
                              ? 'Not reported yet'
                              : '${info!.batteryPercent}% on this phone',
                        ),
                        ListRow(
                          icon: CupertinoIcons.folder,
                          title: 'Node data',
                          subtitle: _dataLabel(info),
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
                              ? 'Available from the node on this phone'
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
                          'config. Layout only. Money, seed and node '
                          'actions always stay native.',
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
                  child: AntCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Node logs',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                            ),
                            GestureDetector(
                              onTap: _logsLoading ? null : _loadLogs,
                              child: Text(
                                _logsLoading ? 'Loading' : 'Refresh',
                                style: TextStyle(
                                  color: colors.quiet,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (_logsLoading && _logs == null)
                          const SkeletonCard(height: 120)
                        else if (_logsError != null)
                          Text(
                            _logsError!,
                            style: Theme.of(context).textTheme.bodyMedium,
                          )
                        else if (_logs == null || _logs!.isEmpty)
                          Text(
                            'No log lines yet.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          )
                        else
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 320),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                _logs!.join('\n'),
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
                    label: 'Diagnostics',
                    primary: false,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            DiagnosticsScreen(controller: controller),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(pagePad, 14, pagePad, 0),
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
