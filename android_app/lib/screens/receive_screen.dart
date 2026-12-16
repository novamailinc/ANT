/// Receive. Fresh address from the node, QR code, copy, save image,
/// share, and an exact amount payment request when asked.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../core/app_controller.dart';
import '../core/money.dart';
import '../core/qr_payload.dart';
import '../services/embedded_node.dart';
import '../theme/ant_theme.dart';
import '../widgets/common.dart';

class ReceiveScreen extends StatefulWidget {
  const ReceiveScreen({super.key, required this.controller, this.fixedAddress});

  final AppController controller;

  /// When opened from Addresses, show that address instead of a fresh one.
  final String? fixedAddress;

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> {
  final GlobalKey _qrKey = GlobalKey();
  String? _address;
  String? _invoice;
  int? _amountSats;
  bool _loading = true;
  String? _error;

  String get _payload {
    if (_invoice != null) return _invoice!;
    return buildReceivePayload(_address ?? '', amountSats: _amountSats);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.fixedAddress != null) {
      setState(() {
        _address = widget.fixedAddress;
        _loading = false;
      });
      return;
    }
    final node = widget.controller.node;
    try {
      final address = await node.newAddress();
      if (!mounted) return;
      setState(() {
        _address = address;
        _loading = false;
      });
    } on NodeException catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.message;
      });
    }
  }

  Future<Uint8List?> _qrPngBytes() async {
    final boundary =
        _qrKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 4);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<void> _saveImage() async {
    final bytes = await _qrPngBytes();
    if (bytes == null || !mounted) return;
    try {
      final hasAccess = await Gal.hasAccess();
      if (!hasAccess) await Gal.requestAccess();
      await Gal.putImageBytes(bytes, name: 'ant_receive_qr');
      if (!mounted) return;
      showAntMessage(context, 'QR image saved');
    } catch (_) {
      if (!mounted) return;
      showAntMessage(context, 'Could not save the image. Try Share instead.');
    }
  }

  Future<void> _share() async {
    final bytes = await _qrPngBytes();
    if (bytes == null) return;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/ant_receive_qr.png');
    await file.writeAsBytes(bytes);
    await Share.shareXFiles(
      [XFile(file.path)],
      text: _payload,
    );
  }

  Future<void> _paymentRequest() async {
    final amountController = TextEditingController();
    final useInvoice = ValueNotifier<bool>(false);
    final result = await showModalBottomSheet<({int sats, bool invoice})>(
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
                  'Payment request',
                  style: Theme.of(sheetContext).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  'Ask for an exact amount. The QR code carries it.',
                  style: Theme.of(sheetContext).textTheme.bodyMedium,
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: amountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        autofocus: true,
                        style: TextStyle(
                          color: colors.text,
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: const InputDecoration(hintText: '0.0010'),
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
                const SizedBox(height: 14),
                ValueListenableBuilder<bool>(
                  valueListenable: useInvoice,
                  builder: (_, value, __) => Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'ANT channel request',
                              style:
                                  Theme.of(sheetContext).textTheme.titleMedium,
                            ),
                            Text(
                              'Instant payment into your channels',
                              style:
                                  TextStyle(color: colors.quiet, fontSize: 14),
                            ),
                          ],
                        ),
                      ),
                      Switch(
                        value: value,
                        activeColor: colors.primaryText,
                        activeTrackColor: colors.primaryFill,
                        onChanged: (next) => useInvoice.value = next,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                PillButton(
                  label: 'Create request',
                  onPressed: () {
                    final sats = parseBtcToSats(amountController.text);
                    if (sats == null) {
                      showAntMessage(sheetContext, 'Enter an amount in BTC');
                      return;
                    }
                    Navigator.of(sheetContext).pop(
                      (sats: sats, invoice: useInvoice.value),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
    if (result == null || !mounted) return;
    if (result.invoice) {
      final node = widget.controller.node;
      try {
        final invoice = await node.addInvoice(result.sats, 'ANT payment');
        if (!mounted) return;
        setState(() {
          _invoice = invoice;
          _amountSats = result.sats;
        });
      } on NodeException catch (error) {
        if (!mounted) return;
        showAntMessage(context, error.message);
      }
    } else {
      setState(() {
        _invoice = null;
        _amountSats = result.sats;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.ant;
    final price = widget.controller.price;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            Row(
              children: [
                Expanded(
                  child: ScreenHeader(
                    title: 'Receive',
                    subtitle: 'Scan to pay this wallet',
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
                      child: Icon(CupertinoIcons.xmark,
                          color: colors.text, size: 20),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
              child: _loading
                  ? const SkeletonCard(height: 420)
                  : _error != null
                      ? ErrorState(message: _error!, onRetry: _load)
                      : AntCard(
                          child: Column(
                            children: [
                              RepaintBoundary(
                                key: _qrKey,
                                child: Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(28),
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      QrImageView(
                                        data: _payload,
                                        size: 248,
                                        backgroundColor: Colors.white,
                                        eyeStyle: const QrEyeStyle(
                                          eyeShape: QrEyeShape.square,
                                          color: Colors.black,
                                        ),
                                        dataModuleStyle:
                                            const QrDataModuleStyle(
                                          dataModuleShape:
                                              QrDataModuleShape.square,
                                          color: Colors.black,
                                        ),
                                      ),
                                      Container(
                                        width: 52,
                                        height: 52,
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: Colors.black,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: Colors.white,
                                            width: 4,
                                          ),
                                        ),
                                        child: const Text(
                                          'A',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 28,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(height: 22),
                              Text(
                                _invoice != null
                                    ? 'ANT payment request'
                                    : shortenMiddle(_address ?? ''),
                                style: TextStyle(
                                  color: colors.text,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                _invoice != null
                                    ? 'Exact amount ${formatBtc(_amountSats ?? 0, withUnit: true)}'
                                    : _amountSats != null
                                        ? 'Exact amount ${formatBtc(_amountSats!, withUnit: true)}'
                                        : 'Fresh address, one payment',
                                style: TextStyle(
                                    color: colors.quiet, fontSize: 15.5),
                              ),
                            ],
                          ),
                        ),
            ),
            if (!_loading && _error == null) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 18, pagePad, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: PillButton(
                        label: 'Copy',
                        primary: false,
                        onPressed: () async {
                          await Clipboard.setData(
                              ClipboardData(text: _payload));
                          if (!context.mounted) return;
                          showAntMessage(context, 'Copied');
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: PillButton(
                          label: 'Save image', onPressed: _saveImage),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 14, pagePad, 0),
                child: PillButton(
                  label: 'Share',
                  primary: false,
                  icon: CupertinoIcons.share,
                  onPressed: _share,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePad, 16, pagePad, 0),
                child: AntCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
                  child: ListRow(
                    icon: CupertinoIcons.qrcode,
                    title: 'Payment request',
                    subtitle: _amountSats == null
                        ? 'Ask for an exact amount'
                        : 'Exact amount ${formatBtc(_amountSats!, withUnit: true)}'
                            '${price?.usd != null ? '  ·  ${formatFiat(_amountSats!, price!.usd!, 'USD')}' : ''}',
                    showChevron: true,
                    onTap: _paymentRequest,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
