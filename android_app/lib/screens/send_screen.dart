/// Send. Bitcoin address or ANT payment request. Amount and fee are
/// reviewed on a native sheet before anything moves. Nothing moves
/// until the user confirms.
library;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../core/qr_payload.dart';
import '../services/node_client.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';
import 'scan_screen.dart';

class SendScreen extends StatefulWidget {
  const SendScreen({super.key, required this.controller});

  final AppController controller;

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final _destination = TextEditingController();
  final _amount = TextEditingController();
  bool _busy = false;
  String? _error;
  Map<String, dynamic>? _decodedInvoice;

  @override
  void dispose() {
    _destination.dispose();
    _amount.dispose();
    super.dispose();
  }

  QrPayload get _payload => parseQrPayload(_destination.text);
  int? get _amountSats {
    if (_payload.kind == QrKind.antInvoice && _decodedInvoice != null) {
      final sats = int.tryParse('${_decodedInvoice!['num_satoshis'] ?? ''}');
      if (sats != null && sats > 0) return sats;
    }
    return parseBtcToSats(_amount.text) ?? _payload.amountSats;
  }

  Future<void> _scan() async {
    final result = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScanScreen()),
    );
    if (result == null || !mounted) return;
    setState(() {
      _destination.text = result;
      _decodedInvoice = null;
      _error = null;
    });
    _maybeDecode();
  }

  Future<void> _maybeDecode() async {
    final payload = _payload;
    if (payload.kind != QrKind.antInvoice) return;
    final node = widget.controller.node;
    if (node == null) return;
    try {
      final decoded = await node.decodeInvoice(payload.invoice!);
      if (!mounted) return;
      setState(() => _decodedInvoice = decoded);
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    }
  }

  Future<void> _review() async {
    final payload = _payload;
    final controller = widget.controller;
    if (!payload.isPayable) {
      setState(() => _error = 'That does not look like a Bitcoin address '
          'or an ANT payment request. Check it and try again.');
      return;
    }
    final amountSats = _amountSats;
    if (amountSats == null) {
      setState(() => _error = 'Enter an amount in BTC.');
      return;
    }
    if (controller.node == null) {
      setState(() => _error = 'Connect your node first. '
          'Open Settings, then Node connection.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });

    int? feeSats;
    if (payload.address != null) {
      feeSats = await controller.node!.estimateFeeSats(
        payload.address!,
        amountSats,
      );
    }
    if (!mounted) return;
    setState(() => _busy = false);

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.ant.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
      ),
      builder: (sheetContext) => _ReviewSheet(
        controller: controller,
        payload: payload,
        amountSats: amountSats,
        feeSats: feeSats,
        label: payload.address == null
            ? null
            : controller.labelFor(payload.address!),
      ),
    );
    if (confirmed != true || !mounted) return;
    await _pay(payload, amountSats);
  }

  Future<void> _pay(QrPayload payload, int amountSats) async {
    final controller = widget.controller;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (payload.kind == QrKind.antInvoice) {
        await controller.node!.payInvoice(payload.invoice!);
      } else {
        await controller.node!.sendCoins(payload.address!, amountSats);
      }
      HapticFeedback.mediumImpact();
      await controller.refreshNode();
      if (!mounted) return;
      showAntMessage(context, 'Payment sent');
      Navigator.of(context).pop();
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'The payment did not go through. No money moved.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ant;
    final controller = widget.controller;
    final amountSats = _amountSats;
    final price = controller.price;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Row(
              children: [
                Expanded(
                  child: ScreenHeader(
                    title: 'Send',
                    subtitle: 'Bitcoin address or ANT payment request',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: pagePad, top: 18),
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.secondaryFill,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        CupertinoIcons.xmark,
                        color: colors.text,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
              child: AntCard(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('To', style: Theme.of(context).textTheme.labelLarge),
                          const SizedBox(height: 6),
                          TextField(
                            controller: _destination,
                            maxLines: 2,
                            autocorrect: false,
                            enableSuggestions: false,
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'Paste address or payment request',
                            ),
                            onChanged: (_) {
                              setState(() {
                                _decodedInvoice = null;
                                _error = null;
                              });
                              _maybeDecode();
                            },
                          ),
                          if (_payload.address != null &&
                              controller.labelFor(_payload.address!) != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: QuietPill(
                                label: controller.labelFor(_payload.address!)!,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: _scan,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 18),
                        child: Icon(
                          CupertinoIcons.qrcode_viewfinder,
                          color: colors.text,
                          size: 34,
                        ),
                      ),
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
                    Text('Amount', style: Theme.of(context).textTheme.labelLarge),
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _amount,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            style: TextStyle(
                              color: colors.text,
                              fontSize: 40,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                            ),
                            decoration: const InputDecoration(hintText: '0.0000'),
                            onChanged: (_) => setState(() => _error = null),
                          ),
                        ),
                        Text(
                          'BTC',
                          style: TextStyle(
                            color: colors.text,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      amountSats != null && price != null && price.hasAny
                          ? [
                              if (price.usd != null)
                                formatFiat(amountSats, price.usd!, 'USD'),
                              if (price.ngn != null)
                                formatFiat(amountSats, price.ngn!, 'NGN'),
                            ].join('  ·  ')
                          : 'Fiat value appears with the live price',
                      style: TextStyle(color: colors.quiet, fontSize: 15.5),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
              child: AntCard(
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                child: Column(
                  children: [
                    ListRow(
                      icon: CupertinoIcons.bolt,
                      title: 'Network fee',
                      subtitle: _payload.kind == QrKind.antInvoice
                          ? 'ANT channel payment, fee shown at review'
                          : 'Estimated by your node at review',
                    ),
                    ListRow(
                      icon: CupertinoIcons.shield,
                      title: 'Route',
                      subtitle: _payload.kind == QrKind.antInvoice
                          ? 'ANT channel, instant after confirm'
                          : 'Bitcoin transaction from your wallet',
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
                label: 'Review payment',
                busy: _busy,
                onPressed: _review,
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                'Nothing moves until you confirm.',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.quiet, fontSize: 15.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewSheet extends StatelessWidget {
  const _ReviewSheet({
    required this.controller,
    required this.payload,
    required this.amountSats,
    required this.feeSats,
    required this.label,
  });

  final AppController controller;
  final QrPayload payload;
  final int amountSats;
  final int? feeSats;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final colors = context.ant;
    final price = controller.price;
    final destination = payload.kind == QrKind.antInvoice
        ? 'ANT payment request'
        : shortenMiddle(payload.address!, head: 16, tail: 6);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pagePad, 14, pagePad, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: colors.secondaryFill,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text('Review payment', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 20),
            _line(context, 'To', label == null ? destination : '$destination  ·  $label'),
            _line(context, 'Amount', formatBtc(amountSats, withUnit: true)),
            if (price != null && price.usd != null)
              _line(context, 'Value', formatFiat(amountSats, price.usd!, 'USD')),
            if (price != null && price.ngn != null)
              _line(context, 'Value in naira', formatFiat(amountSats, price.ngn!, 'NGN')),
            _line(
              context,
              'Network fee',
              feeSats == null
                  ? 'Set by your node'
                  : 'About ${formatBtc(feeSats!, withUnit: true)}',
            ),
            const SizedBox(height: 10),
            Text(
              'Check the destination carefully. Bitcoin payments '
              'cannot be reversed.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 22),
            PillButton(
              label: 'Confirm and send',
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 12),
            PillButton(
              label: 'Cancel',
              primary: false,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: context.ant.text,
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
