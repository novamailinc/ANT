import 'package:ant_android/core/qr_payload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const address = 'bc1qxy2kgdygjrsqtz8f3kawwxyz1234567890abc';

  group('buildReceivePayload', () {
    test('plain address with no amount', () {
      expect(buildReceivePayload(address), address);
    });

    test('exact amount becomes a bitcoin URI', () {
      expect(
        buildReceivePayload(address, amountSats: 100000),
        'bitcoin:$address?amount=0.0010',
      );
    });

    test('label is encoded', () {
      final payload = buildReceivePayload(address, label: 'Shop sales');
      expect(payload, contains('label=Shop%20sales'));
    });
  });

  group('parseQrPayload', () {
    test('plain address', () {
      final payload = parseQrPayload(address);
      expect(payload.kind, QrKind.bitcoinAddress);
      expect(payload.address, address);
    });

    test('bitcoin URI with amount round trips', () {
      final built = buildReceivePayload(address, amountSats: 250000);
      final payload = parseQrPayload(built);
      expect(payload.kind, QrKind.bitcoinUri);
      expect(payload.address, address);
      expect(payload.amountSats, 250000);
    });

    test('ANT invoice', () {
      final payload = parseQrPayload('antbc10u1p3xyzabcdefghijklmnopqrst');
      expect(payload.kind, QrKind.antInvoice);
      expect(payload.invoice, startsWith('antbc'));
    });

    test('rejects junk and bad amounts', () {
      expect(parseQrPayload('').kind, QrKind.unknown);
      expect(parseQrPayload('hello world').kind, QrKind.unknown);
      expect(
        parseQrPayload('bitcoin:$address?amount=abc').kind,
        QrKind.unknown,
      );
      expect(parseQrPayload('bitcoin:notanaddress').kind, QrKind.unknown);
      expect(
        parseQrPayload('https://example.com/pay').kind,
        QrKind.unknown,
      );
    });
  });
}
