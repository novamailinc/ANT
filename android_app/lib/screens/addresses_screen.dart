/// Addresses. Many addresses, one wallet, one seed. Labels are stored
/// on the phone. New addresses come from the node, never from config.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../services/node_client.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';
import 'receive_screen.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  String _filter = 'All';
  bool _busy = false;

  Future<void> _newAddress() async {
    final controller = widget.controller;
    final node = controller.node;
    if (node == null) {
      showAntMessage(context, 'Connect your node first');
      return;
    }
    setState(() => _busy = true);
    try {
      final address = await node.newAddress();
      await controller.setLabel(address, 'Fresh, unused');
      if (!mounted) return;
      showAntMessage(context, 'New address ready');
    } on NodeException catch (error) {
      if (!mounted) return;
      showAntMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editLabel(String address, String current) async {
    final textController = TextEditingController(
      text: current == 'Fresh, unused' ? '' : current,
    );
    final result = await showModalBottomSheet<String>(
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
                  'Address label',
                  style: Theme.of(sheetContext).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  shortenMiddle(address),
                  style: TextStyle(color: colors.quiet, fontSize: 15),
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: textController,
                  autofocus: true,
                  style: TextStyle(
                    color: colors.text,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Main, Shop sales, Savings',
                  ),
                ),
                const SizedBox(height: 22),
                PillButton(
                  label: 'Save label',
                  onPressed: () => Navigator.of(sheetContext)
                      .pop(textController.text.trim()),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (result == null || !mounted) return;
    if (result.isEmpty) {
      await widget.controller.removeLabel(address);
    } else {
      await widget.controller.setLabel(address, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        var entries = controller.labels;
        if (_filter == 'Labeled') {
          entries = entries.where((e) => e.label != 'Fresh, unused').toList();
        } else if (_filter == 'Fresh') {
          entries = entries.where((e) => e.label == 'Fresh, unused').toList();
        }
        return ListView(
          padding: const EdgeInsets.only(bottom: 120),
          children: [
            const ScreenHeader(
              title: 'Addresses',
              subtitle: 'Many addresses, one wallet, one seed',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
              child: Row(
                children: [
                  for (final filter in ['All', 'Labeled', 'Fresh']) ...[
                    GestureDetector(
                      onTap: () => setState(() => _filter = filter),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: _filter == filter
                              ? context.ant.primaryFill
                              : context.ant.secondaryFill,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          filter,
                          style: TextStyle(
                            color: _filter == filter
                                ? context.ant.primaryText
                                : context.ant.text,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pagePad),
                child: EmptyState(
                  icon: CupertinoIcons.creditcard,
                  title: 'No addresses here yet',
                  body: controller.hasNode
                      ? 'Create a fresh address and label it, for example '
                          'Main, Shop sales or Savings.'
                      : 'Connect your node, then create and label addresses.',
                  actionLabel: 'New address',
                  onAction: _newAddress,
                ),
              )
            else
              for (final entry in entries)
                Padding(
                  padding: const EdgeInsets.fromLTRB(pagePad, 0, pagePad, 14),
                  child: AntCard(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => _editLabel(entry.address, entry.label),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.label,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  shortenMiddle(entry.address,
                                      head: 8, tail: 5),
                                  style: TextStyle(
                                    color: context.ant.quiet,
                                    fontSize: 15.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              entry.receivedSats == null
                                  ? '0.0000 BTC'
                                  : formatBtc(entry.receivedSats!,
                                      withUnit: true),
                              style: TextStyle(
                                color: context.ant.text,
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                GestureDetector(
                                  onTap: () async {
                                    await Clipboard.setData(
                                      ClipboardData(text: entry.address),
                                    );
                                    if (!context.mounted) return;
                                    showAntMessage(context, 'Address copied');
                                  },
                                  child: Icon(
                                    CupertinoIcons.doc_on_doc,
                                    color: context.ant.quiet,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 18),
                                GestureDetector(
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ReceiveScreen(
                                        controller: controller,
                                        fixedAddress: entry.address,
                                      ),
                                    ),
                                  ),
                                  child: Icon(
                                    CupertinoIcons.qrcode_viewfinder,
                                    color: context.ant.quiet,
                                    size: 26,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 8, pagePad, 0),
              child: PillButton(
                label: 'New address',
                busy: _busy,
                onPressed: _newAddress,
              ),
            ),
          ],
        );
      },
    );
  }
}
