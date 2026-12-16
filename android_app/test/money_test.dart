import 'package:ant_android/core/money.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatBtc', () {
    test('shows at least four decimals', () {
      expect(formatBtc(5240000), '0.0524');
      expect(formatBtc(1000000), '0.0100');
      expect(formatBtc(0), '0.0000');
      expect(formatBtc(100000000), '1.0000');
    });

    test('keeps small amounts exact', () {
      expect(formatBtc(1), '0.00000001');
      expect(formatBtc(1000), '0.00001');
      expect(formatBtc(123456789), '1.23456789');
    });

    test('unit and sign', () {
      expect(formatBtc(100000, withUnit: true), '0.0010 BTC');
      expect(formatSignedBtc(100000), '+0.0010');
      expect(formatSignedBtc(-50000), '-0.0005');
      expect(formatSignedBtc(0), '0.0000');
    });
  });

  group('parseBtcToSats', () {
    test('parses valid amounts', () {
      expect(parseBtcToSats('0.001'), 100000);
      expect(parseBtcToSats('1'), 100000000);
      expect(parseBtcToSats('0.00000001'), 1);
      expect(parseBtcToSats(' 0.0100 '), 1000000);
    });

    test('rejects invalid amounts', () {
      expect(parseBtcToSats(''), isNull);
      expect(parseBtcToSats('abc'), isNull);
      expect(parseBtcToSats('-1'), isNull);
      expect(parseBtcToSats('0'), isNull);
      expect(parseBtcToSats('0.000000001'), isNull);
      expect(parseBtcToSats('1.2.3'), isNull);
    });
  });

  group('fiat formatting', () {
    test('USD keeps cents and groups thousands', () {
      expect(formatFiat(5240000, 99512, 'USD'), '\$5,214.43');
    });

    test('NGN rounds to whole naira', () {
      expect(formatFiat(100000, 149650000, 'NGN'), '₦149,650');
    });

    test('price line', () {
      expect(formatPrice(99512.4, 'USD'), '\$99,512');
      expect(formatPrice(149650000, 'NGN'), '₦149,650,000');
    });

    test('groupThousands', () {
      expect(groupThousands('7842100'), '7,842,100');
      expect(groupThousands('999'), '999');
      expect(groupThousands('1000'), '1,000');
    });
  });

  test('shortenMiddle keeps head and tail', () {
    expect(
      shortenMiddle('bc1qxy2kgdygjrsqtz8f3kaextra'),
      'bc1qxy2kgdygjrsqtz...extra',
    );
    expect(shortenMiddle('bc1qshort'), 'bc1qshort');
  });
}
