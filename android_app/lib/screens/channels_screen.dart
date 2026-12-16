/// Channels. Instant ANT payments, real Bitcoin.
///
/// One tap channel opening: pick the amount, confirm amount and fee,
/// done. The embedded node connects to known public ANT peers by
/// itself when they exist. Until then the screen says so plainly and
/// lets the user connect a peer by identity and host. No fake peers,
/// ever.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../services/embedded_node.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';

/// Known public ANT peers for automatic connection.
/// Empty until public ANT peers exist. Each entry is pubkey and host.
const List<({String pubkey, String host, String name})> bootstrapPeers = [];

const int recommendedChannelSats = 1000000; // 0.0100 BTC

class ChannelsScreen extends StatefulWidget {
  const ChannelsScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends State<ChannelsScreen> {
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Auto peer: connect to known public peers without being asked.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.controller.peers.isEmpty) {
        _connectBootstrap();
      }
    });
  }

  Future<void> _connectBootstrap() async {
    final controller = widget.controller;
    final node = controller.node;
    if (bootstrapPeers.isEmpty) return;
    setState(() => _busy = true);
    for (final peer in bootstrapPeers) {
      try {
        await node.connectPeer(peer.pubkey, peer.host);
      } catch (_) {
        // One unreachable peer never blocks the rest.
      }
    }
    await controller.refreshNode();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _connectPeerManually() async {
    final pubkeyController = TextEditingController();
    final hostController = TextEditingController();
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ant.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (sheetContext) {
        final colors = sheetContext.ant;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              pagePad,
              24,
              pagePad,
              24 + MediaQuery.of(sheetContext).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Connect a peer',
                  style: Theme.of(sheetContext).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Paste the node identity and host of someone you trust.',
                  style: Theme.of(sheetContext).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Text('Node identity',
                    style: Theme.of(sheetContext).textTheme.labelLarge),
                TextField(
                  controller: pubkeyController,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: TextStyle(color: colors.text, fontSize: 16),
                  decoration: const InputDecoration(hintText: '03a8...'),
                ),
                const SizedBox(height: 16),
                Text('Host',
                    style: Theme.of(sheetContext).textTheme.labelLarge),
                TextField(
                  controller: hostController,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: TextStyle(color: colors.text, fontSize: 16),
                  decoration: const InputDecoration(hintText: 'host:19735'),
                ),
                const SizedBox(height: 22),
                PillButton(
                  label: 'Connect peer',
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (result != true || !mounted) return;
    final node = widget.controller.node;
    setState(() => _busy = true);
    try {
      await node.connectPeer(
        pubkeyController.text.trim(),
        hostController.text.trim(),
      );
      await widget.controller.refreshNode();
      if (!mounted) return;
      showAntMessage(context, 'Peer connected');
    } on NodeException catch (error) {
      if (!mounted) return;
      showAntMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openChannelFlow() async {
    final controller = widget.controller;
    if (controller.peers.isEmpty) {
      showAntMessage(context, 'Connect a peer first, then open the channel');
      return;
    }
    final amountController = TextEditingController(text: '0.0100');
    PeerInfo selectedPeer = controller.peers.first;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ant.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (sheetContext) {
        final colors = sheetContext.ant;
        return StatefulBuilder(
          builder: (sheetContext, setSheetState) => SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                pagePad,
                24,
                pagePad,
                24 + MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Open channel',
                    style: Theme.of(sheetContext).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Your Bitcoin stays yours. The channel lets you pay '
                    'instantly and receive as you spend.',
                    style: Theme.of(sheetContext).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  Text('Amount',
                      style: Theme.of(sheetContext).textTheme.labelLarge),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: amountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 36,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Text(
                        'BTC',
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    children: [
                      for (final preset in ['0.0010', '0.0100', '0.0500'])
                        GestureDetector(
                          onTap: () => setSheetState(
                              () => amountController.text = preset),
                          child: QuietPill(label: '$preset BTC'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text('Peer',
                      style: Theme.of(sheetContext).textTheme.labelLarge),
                  const SizedBox(height: 8),
                  for (final peer in controller.peers)
                    GestureDetector(
                      onTap: () => setSheetState(() => selectedPeer = peer),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Icon(
                              peer.pubkey == selectedPeer.pubkey
                                  ? CupertinoIcons.checkmark_circle_fill
                                  : CupertinoIcons.circle,
                              color: colors.text,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                shortenMiddle(peer.pubkey, head: 12, tail: 6),
                                style: TextStyle(
                                  color: colors.text,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              peer.address,
                              style:
                                  TextStyle(color: colors.quiet, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Text(
                    'A Bitcoin network fee is paid once to open the '
                    'channel. Your node sets it. Nothing locks until '
                    'you confirm.',
                    style: Theme.of(sheetContext).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 20),
                  PillButton(
                    label: 'Confirm and open',
                    onPressed: () => Navigator.of(sheetContext).pop(true),
                  ),
                  const SizedBox(height: 12),
                  PillButton(
                    label: 'Cancel',
                    primary: false,
                    onPressed: () => Navigator.of(sheetContext).pop(false),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (confirmed != true || !mounted) return;
    final amountSats = parseBtcToSats(amountController.text);
    if (amountSats == null) {
      showAntMessage(context, 'Enter an amount in BTC');
      return;
    }
    setState(() => _busy = true);
    try {
      await controller.node.openChannel(selectedPeer.pubkey, amountSats);
      await controller.refreshNode();
      if (!mounted) return;
      showAntMessage(
          context, 'Channel opening. It activates after confirmation.');
    } on NodeException catch (error) {
      if (!mounted) return;
      showAntMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _closeChannel(ChannelInfo channel) async {
    final confirmed = await showModalBottomSheet<bool>(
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
                'Close channel',
                style: Theme.of(sheetContext).textTheme.headlineMedium,
              ),
              const SizedBox(height: 10),
              Text(
                'Your ${formatBtc(channel.localSats, withUnit: true)} returns '
                'to your Bitcoin wallet after confirmation. A network '
                'fee applies.',
                style: Theme.of(sheetContext).textTheme.bodyMedium,
              ),
              const SizedBox(height: 22),
              PillButton(
                label: 'Confirm close',
                onPressed: () => Navigator.of(sheetContext).pop(true),
              ),
              const SizedBox(height: 12),
              PillButton(
                label: 'Keep channel',
                primary: false,
                onPressed: () => Navigator.of(sheetContext).pop(false),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.controller.node.closeChannel(channel);
      await widget.controller.refreshNode();
      if (!mounted) return;
      showAntMessage(context, 'Channel closing');
    } on NodeException catch (error) {
      if (!mounted) return;
      showAntMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final colors = context.ant;
        return RefreshIndicator(
          color: colors.text,
          backgroundColor: colors.card,
          onRefresh: controller.refreshNode,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 120),
            children: [
              const ScreenHeader(
                title: 'Channels',
                subtitle: 'Instant ANT payments, real Bitcoin',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                child: AntCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recommended channel',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '${formatBtc(recommendedChannelSats)} BTC',
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 42,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        controller.peers.isEmpty
                            ? 'Connect a peer to open your first channel'
                            : 'Peer connected. One tap opens it.',
                        style: TextStyle(color: colors.quiet, fontSize: 15.5),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Send capacity after opening',
                              style: TextStyle(
                                  color: colors.quiet, fontSize: 15.5),
                            ),
                          ),
                          Text(
                            formatBtc(recommendedChannelSats, withUnit: true),
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Receive capacity grows as you spend',
                        style: TextStyle(color: colors.quiet, fontSize: 15.5),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                child: PillButton(
                  label: 'Open channel',
                  busy: _busy,
                  onPressed: _openChannelFlow,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 28, pagePad, 0),
                child: Text(
                  'Peers',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 14, pagePad, 0),
                child: controller.peers.isEmpty
                    ? EmptyState(
                        icon: CupertinoIcons.link,
                        title: 'No peers connected yet',
                        body: bootstrapPeers.isEmpty
                            ? 'Public ANT peers are not live yet, so there '
                                'is nobody to connect to automatically. '
                                'Connect someone you know by node identity.'
                            : 'Tap below and ANT connects for you.',
                        actionLabel: bootstrapPeers.isEmpty
                            ? 'Connect a peer'
                            : 'Connect automatically',
                        onAction: bootstrapPeers.isEmpty
                            ? _connectPeerManually
                            : _connectBootstrap,
                      )
                    : AntCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 8,
                        ),
                        child: Column(
                          children: [
                            for (final peer in controller.peers)
                              ListRow(
                                icon: CupertinoIcons.link,
                                title: shortenMiddle(peer.pubkey,
                                    head: 12, tail: 6),
                                subtitle: peer.address.isEmpty
                                    ? 'Connected'
                                    : peer.address,
                              ),
                            ListRow(
                              icon: CupertinoIcons.add_circled,
                              title: 'Connect another peer',
                              onTap: _connectPeerManually,
                            ),
                          ],
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 28, pagePad, 0),
                child: Text(
                  'Your channels',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              const SizedBox(height: 14),
              if (controller.nodeLoading && controller.channels.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: pagePad),
                  child: SkeletonCard(height: 170),
                )
              else if (controller.channels.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: pagePad),
                  child: EmptyState(
                    icon: CupertinoIcons.link,
                    title: 'No channels yet',
                    body: 'Open your first channel above. '
                        '0.0100 BTC is a good size for real payments.',
                  ),
                )
              else
                for (final channel in controller.channels)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(pagePad, 0, pagePad, 14),
                    child: AntCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${shortenMiddle(channel.remotePubkey, head: 10, tail: 5)}'
                                  '  ·  ${channel.active ? 'Active' : 'Pending'}',
                                  style:
                                      Theme.of(context).textTheme.titleMedium,
                                ),
                              ),
                              GestureDetector(
                                onTap: () => _closeChannel(channel),
                                child: Text(
                                  'Close',
                                  style: TextStyle(
                                    color: colors.quiet,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: LinearProgressIndicator(
                              value: channel.capacitySats == 0
                                  ? 0
                                  : channel.localSats / channel.capacitySats,
                              minHeight: 14,
                              backgroundColor: colors.secondaryFill,
                              valueColor: AlwaysStoppedAnimation(colors.text),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Send ${formatBtc(channel.localSats, withUnit: true)}',
                                  style: TextStyle(
                                    color: colors.text,
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              Text(
                                'Receive ${formatBtc(channel.remoteSats, withUnit: true)}',
                                style: TextStyle(
                                    color: colors.quiet, fontSize: 15.5),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        );
      },
    );
  }
}
