/// QR payload rules for ANT.
///
/// Receive codes carry a plain Bitcoin address, or a bitcoin URI with an
/// exact amount when the user asks for one. ANT payment requests use the
/// antbc invoice prefix. Parsing is strict: anything unrecognised is
/// rejected so a scanned code can never silently become a payment.
library;

import 'money.dart';

enum QrKind { bitcoinAddress, bitcoinUri, antInvoice, unknown }

class QrPayload {
  const QrPayload({
    required this.kind,
    this.address,
    this.invoice,
    this.amountSats,
    this.label,
  });

  final QrKind kind;
  final String? address;
  final String? invoice;
  final int? amountSats;
  final String? label;

  bool get isPayable => kind != QrKind.unknown;
}

final RegExp _bech32 = RegExp(r'^(bc1|tb1|bcrt1)[a-z0-9]{8,87}$');
final RegExp _legacy = RegExp(r'^[13][a-km-zA-HJ-NP-Z1-9]{25,39}$');

bool looksLikeBitcoinAddress(String value) {
  final text = value.trim();
  return _bech32.hasMatch(text.toLowerCase()) || _legacy.hasMatch(text);
}

bool looksLikeAntInvoice(String value) {
  final text = value.trim().toLowerCase();
  return text.startsWith('antbc') && text.length > 20;
}

/// Builds the receive QR content. With no amount the code is the plain
/// address, which every Bitcoin wallet can scan. With an amount it is a
/// bitcoin URI carrying the exact BTC value.
String buildReceivePayload(String address, {int? amountSats, String? label}) {
  final clean = address.trim();
  if (amountSats == null && (label == null || label.isEmpty)) return clean;
  final params = <String>[];
  if (amountSats != null) {
    params.add('amount=${formatBtc(amountSats)}');
  }
  if (label != null && label.isNotEmpty) {
    params.add('label=${Uri.encodeComponent(label)}');
  }
  return 'bitcoin:$clean?${params.join('&')}';
}

/// Parses scanned or pasted text into a payable payload or unknown.
QrPayload parseQrPayload(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return const QrPayload(kind: QrKind.unknown);

  if (looksLikeAntInvoice(text)) {
    return QrPayload(kind: QrKind.antInvoice, invoice: text.toLowerCase());
  }

  final lower = text.toLowerCase();
  if (lower.startsWith('bitcoin:')) {
    final rest = text.substring('bitcoin:'.length);
    final splitAt = rest.indexOf('?');
    final address = splitAt == -1 ? rest : rest.substring(0, splitAt);
    if (!looksLikeBitcoinAddress(address)) {
      return const QrPayload(kind: QrKind.unknown);
    }
    int? amountSats;
    String? label;
    if (splitAt != -1) {
      final query = Uri.splitQueryString(rest.substring(splitAt + 1));
      final amount = query['amount'];
      if (amount != null) {
        amountSats = parseBtcToSats(amount);
        if (amountSats == null) {
          return const QrPayload(kind: QrKind.unknown);
        }
      }
      label = query['label'];
      // Unknown parameters are ignored. ANT invoices must be scanned
      // as their own code, never smuggled inside an address URI.
    }
    return QrPayload(
      kind: QrKind.bitcoinUri,
      address: address,
      amountSats: amountSats,
      label: label,
    );
  }

  if (looksLikeBitcoinAddress(text)) {
    return QrPayload(kind: QrKind.bitcoinAddress, address: text);
  }

  return const QrPayload(kind: QrKind.unknown);
}
